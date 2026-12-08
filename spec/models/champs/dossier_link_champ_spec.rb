# frozen_string_literal: true

describe Champs::DossierLinkChamp, type: :model do
  let(:public_type_de_champs) { [{ type: :dossier_link, mandatory: }] }
  let(:procedure) { create(:procedure, public_type_de_champs:) }
  let(:dossier) { create(:dossier, :en_construction, procedure:) }
  let(:champ) { dossier.public_root_champs.first.tap { _1.update(value:) } }
  let(:value) { nil }
  let(:mandatory) { false }

  describe 'validation' do
    subject { champ.validate(:champ_value) }

    context 'when not mandatory' do
      let(:mandatory) { false }
      let(:value) { nil }
      it { is_expected.to be_truthy }
    end

    context 'when mandatory' do
      let(:mandatory) { true }
      context 'when valid id' do
        let(:value) { create(:dossier, :en_construction).id }
        it { is_expected.to be_truthy }
      end

      context 'when invalid id' do
        let(:value) { 'kthxbye' }

        it 'is invalid with only the format error' do
          is_expected.to be_falsey
          expect(champ.errors).to be_of_kind(:value, :invalid)
          expect(champ.errors).not_to be_of_kind(:value, :not_found)
        end
      end

      context 'when a valid id is followed by other characters' do
        let(:value) { "#{create(:dossier, :en_construction).id} abc" }

        it 'is invalid with a format error' do
          is_expected.to be_falsey
          expect(champ.errors).to be_of_kind(:value, :invalid)
        end
      end

      context 'when id of a deleted dossier' do
        let(:value) { create(:deleted_dossier).dossier_id }

        it { is_expected.to be_truthy }
      end

      context 'when id of a brouillon dossier' do
        let(:value) { create(:dossier).id }

        it 'is invalid with brouillon_not_allowed error' do
          is_expected.to be_falsey
          expect(champ.errors.added?(:value, :brouillon_not_allowed)).to be(true)
        end
      end
    end
  end

  describe 'dossier_in_allowed_procedures validation' do
    subject { champ.validate(:champ_value) }

    let(:mandatory) { false }
    let(:user) { dossier.user }
    let(:allowed_procedure) { create(:procedure) }
    let(:other_procedure) { create(:procedure) }
    let(:type_de_champ) { procedure.draft_revision.type_de_champs.first }

    before do
      type_de_champ.update!(options: type_de_champ.options.merge(
        'procedures_limit' => '1',
        'dossier_link_procedure_ids' => [allowed_procedure.id]
      ))
    end

    context 'when dossier belongs to an allowed procedure and to the current user' do
      let(:value) { create(:dossier, :en_construction, procedure: allowed_procedure, user:).id }
      it { is_expected.to be_truthy }
    end

    context 'when dossier is expired (auto-deleted) but belongs to an allowed procedure and to the current user' do
      let(:value) { create(:dossier, :en_construction, :hidden_by_expired, procedure: allowed_procedure, user:).id }
      it { is_expected.to be_truthy }
    end

    context 'when dossier does not belong to an allowed procedure' do
      let(:value) { create(:dossier, :en_construction, procedure: other_procedure, user:).id }

      it 'is invalid with correct error message' do
        is_expected.to be_falsey
        expect(champ.errors.full_messages).to include("Ce dossier ne fait pas partie des démarches autorisées par l’administration")
      end
    end

    context 'when dossier belongs to another user' do
      let(:value) { create(:dossier, :en_construction, procedure: allowed_procedure).id }

      it 'is invalid with correct error message' do
        is_expected.to be_falsey
        expect(champ.errors.full_messages).to include("Ce dossier n’a pas été déposé depuis votre compte")
      end
    end

    context 'when dossier belongs to another user and to another procedure' do
      let(:value) { create(:dossier, :en_construction, procedure: other_procedure).id }

      it 'does not reveal the procedure of the dossier' do
        is_expected.to be_falsey
        expect(champ.errors).to be_of_kind(:value, :not_owned)
        expect(champ.errors).not_to be_of_kind(:value, :not_in_allowed_procedures)
      end
    end

    context 'when dossier is a brouillon of another user' do
      let(:value) { create(:dossier, procedure: allowed_procedure).id }

      it 'does not reveal the state of the dossier' do
        is_expected.to be_falsey
        expect(champ.errors).to be_of_kind(:value, :not_owned)
        expect(champ.errors).not_to be_of_kind(:value, :brouillon_not_allowed)
      end
    end

    context 'when deleted dossier belongs to an allowed procedure and to the current user' do
      let(:value) { create(:deleted_dossier, procedure: allowed_procedure, user_id: user.id).dossier_id }
      it { is_expected.to be_truthy }
    end

    context 'when deleted dossier does not belong to an allowed procedure' do
      let(:value) { create(:deleted_dossier, procedure: other_procedure, user_id: user.id).dossier_id }

      it 'is invalid with correct error message' do
        is_expected.to be_falsey
        expect(champ.errors).to be_of_kind(:value, :not_in_allowed_procedures)
      end
    end

    context 'when deleted dossier belongs to another user' do
      let(:value) { create(:deleted_dossier, procedure: allowed_procedure).dossier_id }

      it 'is invalid' do
        is_expected.to be_falsey
        expect(champ.errors).to be_of_kind(:value, :not_owned)
      end
    end

    context 'when procedures_limit is not enabled' do
      before do
        type_de_champ.update!(options: type_de_champ.options.merge('procedures_limit' => nil))
      end

      let(:value) { create(:dossier, :en_construction, procedure: other_procedure).id }
      it { is_expected.to be_truthy }
    end

    context 'when no allowed procedures configured' do
      before do
        type_de_champ.update!(options: type_de_champ.options.merge('dossier_link_procedure_ids' => []))
      end

      let(:value) { create(:dossier, :en_construction, procedure: other_procedure).id }
      it { is_expected.to be_truthy }
    end

    context 'when the dossier is a brouillon of the current user on another procedure' do
      let(:value) { create(:dossier, procedure: other_procedure, user:).id }

      it 'reports the procedure, not the state' do
        is_expected.to be_falsey
        expect(champ.errors).to be_of_kind(:value, :not_in_allowed_procedures)
      end
    end

    context 'on a private annotation' do
      let(:procedure) { create(:procedure, private_type_de_champs: [{ type: :dossier_link }]) }
      let(:champ) { dossier.private_root_champs.first.tap { it.update(value:) } }
      let(:type_de_champ) { procedure.draft_revision.type_de_champs.first }

      context 'when the dossier belongs to the applicant on another procedure' do
        let(:value) { create(:dossier, :en_construction, procedure: other_procedure, user:).id }

        it 'does not tell the instructeur the dossier belongs to the applicant' do
          is_expected.to be_falsey
          expect(champ.errors.full_messages).to include("Ce dossier n’a pas été déposé par l’usager sur une des démarches autorisées par l’administration")
        end
      end

      context 'when the dossier belongs to another user on an allowed procedure' do
        let(:value) { create(:dossier, :en_construction, procedure: allowed_procedure).id }

        it 'gives the same error' do
          is_expected.to be_falsey
          expect(champ.errors).to be_of_kind(:value, :not_applicant_dossier_in_allowed_procedures)
        end
      end
    end
  end

  describe '#selectable?' do
    let(:allowed_procedure) { create(:procedure) }
    let(:type_de_champ) { procedure.draft_revision.type_de_champs.first }

    subject { champ.selectable? }

    context 'when the field is not limited to procedures' do
      it { is_expected.to be(false) }
    end

    context 'when the field is limited' do
      before do
        type_de_champ.update!(options: type_de_champ.options.merge(
          'procedures_limit' => '1',
          'dossier_link_procedure_ids' => [allowed_procedure.id]
        ))
      end

      context 'and the user has a submitted dossier on an allowed procedure' do
        before { create(:dossier, :en_construction, procedure: allowed_procedure, user: dossier.user) }

        it { is_expected.to be(true) }
      end

      context 'and the user has no dossier to propose' do
        it { is_expected.to be(false) }
      end

      context 'and the user only has an expired (auto-deleted) dossier' do
        before { create(:dossier, :en_construction, :hidden_by_expired, procedure: allowed_procedure, user: dossier.user) }

        it { is_expected.to be(true) }
      end
    end
  end

  describe '#linkable_dossiers_by_procedure' do
    let(:allowed_procedure) { create(:procedure) }
    let(:type_de_champ) { procedure.draft_revision.type_de_champs.first }
    let(:user) { dossier.user }

    before do
      type_de_champ.update!(options: type_de_champ.options.merge(
        'procedures_limit' => '1',
        'dossier_link_procedure_ids' => [allowed_procedure.id]
      ))
    end

    subject { champ.linkable_dossiers_by_procedure.values.flatten.map(&:id) }

    context 'with an expired (soft-deleted, still present) deposited dossier' do
      let!(:expired_dossier) { create(:dossier, :en_construction, :hidden_by_expired, procedure: allowed_procedure, user:) }

      it { is_expected.to include(expired_dossier.id) }
    end

    context 'with a dossier the user deleted himself' do
      let!(:hidden_dossier) { create(:dossier, :en_construction, :hidden_by_user, procedure: allowed_procedure, user:) }

      it { is_expected.not_to include(hidden_dossier.id) }
    end

    context 'with an en_instruction dossier the user deleted himself' do
      let!(:hidden_dossier) { create(:dossier, :en_instruction, :hidden_by_user, procedure: allowed_procedure, user:) }

      it { is_expected.not_to include(hidden_dossier.id) }
    end

    context 'with a deposited dossier purged for expiration (DeletedDossier reason: expired)' do
      let!(:deleted) do
        create(:deleted_dossier, reason: :expired, user_id: user.id, procedure: allowed_procedure,
                                 dossier_id: 99_999, depose_at: 3.days.ago.to_date)
      end

      it { is_expected.to include(deleted.dossier_id) }
    end

    context 'with a purged dossier deleted for another reason (DeletedDossier reason: user_request)' do
      let!(:deleted) do
        create(:deleted_dossier, reason: :user_request, user_id: user.id, procedure: allowed_procedure,
                                 dossier_id: 99_998, depose_at: 3.days.ago.to_date)
      end

      it { is_expected.not_to include(deleted.dossier_id) }
    end
  end
end
