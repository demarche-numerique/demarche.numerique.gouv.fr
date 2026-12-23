# frozen_string_literal: true

describe DossierChampSuggestionSelectionConcern do
  include Logic

  before_all { seed "cases/champ_suggestions" }

  let(:source) { procedures.suggestions_source }
  let(:target) { procedures.suggestions_target }
  let(:dossier) { dossiers.suggestions_brouillon }
  let(:usager) { users.usager }

  def tdc(procedure, type_champ) = procedure.published_revision.public_root_type_de_champs.find { it.type_champ == type_champ }

  def to_insert_for(type_champ, from: dossier) = from.champ_suggestions_to_insert.filter { it[:type_champ] == type_champ }

  def deposit(procedure, values, depose_at: Time.zone.now, user: usager)
    deposited = create(:dossier, procedure:, user:)
    values.each do |type_champ, value|
      deposited.champ_for_update(tdc(procedure, type_champ), updated_by: user.email).update!(value:)
    end
    deposited.update_columns(state: Dossier.states.fetch(:en_construction), depose_at:)
    deposited
  end

  def champ_of(dossier, procedure, type_champ) = ChampData.find_by!(dossier_id: dossier.id, stable_id: tdc(procedure, type_champ).stable_id, stream: Dossier::MAIN_STREAM)

  def query_count(&) = count_queries(matching: /\bchamps\b/, &)

  before do
    enable_champ_matching(source, target)
  end

  describe 'nominal case' do
    it 'suggests the value of each champ, on the champ of the brouillon' do
      to_insert = dossier.champ_suggestions_to_insert

      expect(to_insert.map { it[:type_champ] }).to match_array(['text', 'textarea', 'date', 'datetime', 'email', 'phone'])
      expect(to_insert.map { it[:position] }.uniq).to eq([1])

      email = to_insert.find { it[:type_champ] == 'email' }
      expect(email).to include(
        dossier_id: dossier.id,
        source_dossier_id: dossiers.suggestions_source.id,
        procedure_id: target.id,
        source_procedure_id: source.id,
        stable_id: tdc(target, 'email').stable_id,
        source_champ_id: champ_of(dossiers.suggestions_source, source, 'email').id,
        type: 'ChampSuggestions::EmailSuggestion',
        validation_errors: nil,
        source_payload: { 'attributes' => { 'value' => 'marlene@exemple.fr' } }
      )
      expect(email[:score]).to be > 0.5
    end

    it 'is insertable as is, and neither saves a champ nor touches the dossier' do
      to_insert = nil
      expect { to_insert = dossier.champ_suggestions_to_insert }.not_to change { dossier.reload.updated_at }
      expect { ChampSuggestion.insert_all(to_insert) }.to change { ChampSuggestion.where(dossier_id: dossier.id).count }.by(to_insert.size)
      expect(ChampData.where(dossier_id: dossier.id).pluck(:value).compact).to be_empty
    end

    it 'reads champs once' do
      expect(query_count { dossier.champ_suggestions_to_insert }).to eq(1)
    end
  end

  describe 'without a match' do
    it 'returns nothing and never reads champs' do
      TypeDeChampMatch.where(left_procedure_id: source.id).delete_all

      to_insert = nil
      expect(query_count { to_insert = dossier.champ_suggestions_to_insert }).to eq(0)
      expect(to_insert).to eq([])
    end

    it 'ignores a match below the confirmation score' do
      TypeDeChampMatch.where(left_procedure_id: source.id).update_all(matching_users_count: 3)

      expect(dossier.champ_suggestions_to_insert).to eq([])
    end

    it 'ignores a partner that no longer has the flag' do
      Flipper.disable(:champ_matching, ProcedureFlipperActor.new(source.id))

      expect(dossier.champ_suggestions_to_insert).to eq([])
    end

    it 'ignores the matches whose champ is not in the revision of the dossier' do
      TypeDeChampMatch.where(left_procedure_id: source.id).update_all(right_stable_id: 0)

      expect(dossier.champ_suggestions_to_insert).to eq([])
    end
  end

  describe 'orientation' do
    it 'reads the matches the other way round when the brouillon is on the left' do
      brouillon = create(:dossier, procedure: source, user: usager)
      deposit(target, { 'email' => 'cible@exemple.fr' }, depose_at: 1.hour.ago)

      suggestion = to_insert_for('email', from: brouillon).sole

      expect(suggestion).to include(
        procedure_id: source.id,
        source_procedure_id: target.id,
        stable_id: tdc(source, 'email').stable_id,
        source_payload: { 'attributes' => { 'value' => 'cible@exemple.fr' } }
      )
    end
  end

  describe 'source dossiers' do
    it 'keeps the 5 most recent per procedure' do
      5.times { deposit(source, { 'email' => 'recent@exemple.fr' }, depose_at: (it + 1).minutes.ago) }

      to_insert = to_insert_for('email')

      expect(to_insert.size).to eq(1)
      expect(to_insert.sole[:source_payload]).to eq({ 'attributes' => { 'value' => 'recent@exemple.fr' } })
    end

    it 'ignores dossiers of tiers, undeposited and hidden ones' do
      dossiers.suggestions_source.update_column(:for_tiers, true)
      deposit(source, { 'email' => 'a@exemple.fr' }).update_column(:depose_at, nil)
      deposit(source, { 'email' => 'b@exemple.fr' }).update_column(:hidden_by_user_at, Time.zone.now)

      expect(dossier.champ_suggestions_to_insert).to eq([])
    end

    it 'ignores a dossier received by transfer: its values are its previous owner\'s' do
      DossierTransferLog.create!(dossier: dossiers.suggestions_source, from: 'ancien@exemple.fr', to: usager.email)

      expect(dossier.champ_suggestions_to_insert).to eq([])
    end

    it 'ignores the dossiers of another user' do
      deposit(source, { 'email' => 'autre@exemple.fr' }, user: create(:user))

      expect(to_insert_for('email').map { it[:source_payload]['attributes']['value'] }).to eq(['marlene@exemple.fr'])
    end

    it 'ignores the private champs and the ones in a repetition' do
      ChampData.where(dossier_id: dossiers.suggestions_source.id).update_all(private: true)
      expect(dossier.champ_suggestions_to_insert).to eq([])

      ChampData.where(dossier_id: dossiers.suggestions_source.id).update_all(private: false, row_id: 'abc')
      expect(dossier.champ_suggestions_to_insert).to eq([])
    end
  end

  describe 'ranking' do
    let(:third) { create(:procedure, :published, public_type_de_champs: [{ type: :text, stable_id: 7001 }]) }
    let(:text_x) { tdc(target, 'text') }

    before do
      Flipper.enable(:champ_matching, ProcedureFlipperActor.new(third.id))
      overlap = ProcedureUserOverlap.create!(left_procedure: target, right_procedure: third, common_users_count: 30, champs_computed_at: Time.current)
      overlap.type_de_champ_matches.create!(left_stable_id: text_x.stable_id, right_stable_id: 7001, common_users_count: 30, matching_users_count: third_matching)
      other = create(:dossier, procedure: third, user: usager)
      other.champ_for_update(third.active_revision.public_root_type_de_champs.first, updated_by: usager.email).update!(value: third_value)
      other.update_columns(state: Dossier.states.fetch(:en_construction), depose_at: 1.hour.ago)
    end

    let(:third_value) { 'Autre prénom' }

    def text_values = to_insert_for('text').map { [it[:position], it[:source_payload]['attributes']['value']] }

    context 'with an equal score' do
      let(:third_matching) { 30 }

      it 'puts the most recent first' do
        expect(text_values).to eq([[1, 'Autre prénom'], [2, 'Marlène']])
      end

      context 'when both carry the same value' do
        let(:third_value) { 'marlène ' }

        it 'keeps one of them' do
          expect(text_values.size).to eq(1)
        end
      end
    end

    context 'with a lower score' do
      let(:third_matching) { 25 }

      it 'puts the best score first, however recent the other one is' do
        expect(text_values).to eq([[1, 'Marlène'], [2, 'Autre prénom']])
      end
    end
  end

  describe 'one value per source dossier' do
    before do
      overlap = ProcedureUserOverlap.find_by!(left_procedure_id: source.id, right_procedure_id: target.id)
      overlap.type_de_champ_matches.find_by!(right_stable_id: tdc(target, 'textarea').stable_id).update!(matching_users_count: 25)
      overlap.type_de_champ_matches.create!(left_stable_id: tdc(source, 'text').stable_id, right_stable_id: tdc(target, 'textarea').stable_id, common_users_count: 30, matching_users_count: 30)
    end

    it 'takes the champ of the best couple' do
      expect(to_insert_for('textarea').map { it[:source_payload]['attributes']['value'] }).to eq(['Marlène'])
    end

    it 'falls back on the next couple when the best one is empty' do
      champ_of(dossiers.suggestions_source, source, 'text').update!(value: nil)

      expect(to_insert_for('textarea').map { it[:source_payload]['attributes']['value'] }).to eq(["Affichage, notes de service,\nréunions d’information"])
    end
  end

  describe 'a value the target cannot take' do
    def text_values = to_insert_for('text').map { it[:source_payload]['attributes']['value'] }

    # The multi-line textarea of the source becomes the best couple of the single-line text.
    before do
      overlap = ProcedureUserOverlap.find_by!(left_procedure_id: source.id, right_procedure_id: target.id)
      overlap.type_de_champ_matches.find_by!(right_stable_id: tdc(target, 'text').stable_id).update!(matching_users_count: 25)
      overlap.type_de_champ_matches.create!(left_stable_id: tdc(source, 'textarea').stable_id, right_stable_id: tdc(target, 'text').stable_id, common_users_count: 30, matching_users_count: 30)
    end

    it 'falls back on the next couple of the same dossier' do
      expect(text_values).to eq(['Marlène'])
    end

    it 'does not evict the same value given on one line in another dossier' do
      deposit(source, { 'textarea' => "Jean\nPierre" }, depose_at: 1.minute.ago)
      deposit(source, { 'text' => 'Jean Pierre' }, depose_at: 2.minutes.ago)

      expect(text_values).to contain_exactly('Marlène', 'Jean Pierre')
    end
  end

  describe 'two times of the same day' do
    it 'offers both on a datetime champ' do
      deposit(source, { 'datetime' => '2025-10-10T15:52:00+02:00' }, depose_at: 1.minute.ago)

      expect(to_insert_for('datetime').map { it[:source_payload]['attributes']['value'] }).to contain_exactly('2025-10-10T08:35:00+02:00', '2025-10-10T15:52:00+02:00')
    end
  end

  describe 'at most 3 valid suggestions per champ' do
    it 'stops after the third, most recent first' do
      4.times { deposit(source, { 'email' => "valeur#{it}@exemple.fr" }, depose_at: (it + 1).minutes.ago) }

      to_insert = to_insert_for('email')

      expect(to_insert.map { it[:position] }).to eq([1, 2, 3])
      expect(to_insert.map { it[:source_payload]['attributes']['value'] }).to eq(['valeur0@exemple.fr', 'valeur1@exemple.fr', 'valeur2@exemple.fr'])
    end
  end

  describe 'validation at build' do
    before { deposit(source, { 'email' => 'pas un email' }, depose_at: 1.minute.ago) }

    it 'keeps an invalid value without payload, with its error kinds' do
      to_insert = to_insert_for('email')
      invalid, valid = to_insert.partition { it[:validation_errors] }.map(&:sole)

      expect(invalid).to include(position: nil, source_payload: nil, type: 'ChampSuggestions::EmailSuggestion')
      expect(invalid[:validation_errors]).to all(be_a(String)).and(be_present)
      expect(valid).to include(position: 1, validation_errors: nil)
    end

    it 'does not let a rejected variant evict an accepted one carrying the same value' do
      allow_any_instance_of(Dossier).to receive(:champ_suggestion_validation_errors).and_wrap_original do |original, type_de_champ, attributes|
        attributes['value'].include?('-') ? ['invalid'] : original.call(type_de_champ, attributes)
      end
      deposit(source, { 'text' => 'Jean-Pierre' }, depose_at: 1.minute.ago)
      deposit(source, { 'text' => 'Jean Pierre' }, depose_at: 2.minutes.ago)

      to_insert = to_insert_for('text')

      expect(to_insert.filter_map { it[:source_payload]&.dig('attributes', 'value') }).to include('Jean Pierre')
      expect(to_insert.count { it[:validation_errors] }).to eq(1)
    end

    it 'validates a conditionally hidden champ all the same' do
      email = tdc(target, 'email')
      email.update!(condition: ds_eq(champ_value(tdc(target, 'text').stable_id), constant('jamais')))
      brouillon = Dossier.find(dossier.id)

      expect(email.build_champ(dossier: brouillon).visible?).to be(false)
      invalid = to_insert_for('email', from: brouillon).find { it[:validation_errors] }

      expect(invalid[:validation_errors]).to be_present
    end
  end
end

describe Procedure, '#champ_suggestion_partner_ids' do
  before_all { seed "cases/champ_suggestions" }

  let(:source) { procedures.suggestions_source }
  let(:target) { procedures.suggestions_target }

  before do
    enable_champ_matching(source, target)
  end

  it 'finds the partner from either side of the pair' do
    expect(target.champ_suggestion_partner_ids).to eq([source.id])
    expect(source.champ_suggestion_partner_ids).to eq([target.id])
  end

  it 'ignores a pair whose champs were never computed' do
    ProcedureUserOverlap.update_all(champs_computed_at: nil)

    expect(target.champ_suggestion_partner_ids).to eq([])
  end

  it 'ignores a partner without the flag' do
    Flipper.disable(:champ_matching, ProcedureFlipperActor.new(source.id))

    expect(target.champ_suggestion_partner_ids).to eq([])
  end
end
