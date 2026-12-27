# frozen_string_literal: true

describe TypeDeChamp do
  describe 'type_champs labels' do
    it 'translates every type_champ in fr and en' do
      missing = [:fr, :en].flat_map do |locale|
        TypeDeChamp.type_champs.keys
          .reject { I18n.exists?("activerecord.attributes.type_de_champ.type_champs.#{it}", locale) }
          .map { "#{locale}.#{it}" }
      end

      expect(missing).to be_empty
    end
  end

  describe 'validation' do
    context 'type' do
      before_all { seed "cases/champs" }

      it do
        is_expected.not_to allow_value(nil).for(:type_champ)
        is_expected.not_to allow_value('').for(:type_champ)
      end

      let(:procedure) { procedures.tous_champs }
      let(:dossier) { dossiers.tous_champs }

      it do
        dossier.revision.public_root_type_de_champs.each do |type_de_champ|
          champ = dossier.champ(type_de_champ.public_id(nil))
          expect(type_de_champ.class.name).to match(/^TypesDeChamp::/)
          expect(champ.class.name).to match(/^Champs::/)
        end
      end
    end

    context 'prefill_with_france_connect_information' do
      let(:procedure) { create(:procedure) }
      let(:tdc) { create(:type_de_champ_date, procedure:) }

      it 'clears prefill_with_france_connect_information when birthdate is disabled' do
        tdc.update!(options: { 'birthdate' => '0', 'prefill_with_france_connect_information' => '1' })
        expect(tdc.prefill_with_france_connect_information).to be_nil
      end
    end

    context 'description' do
      it do
        is_expected.to allow_value(nil).for(:description)
        is_expected.to allow_value('').for(:description)
        is_expected.to allow_value('blabla').for(:description)
      end
    end

    context 'stable_id' do
      it {
        type_de_champ = create(:type_de_champ_text, stable_id: nil)
        expect(type_de_champ.id).to eq(type_de_champ.stable_id)
        cloned_type_de_champ = type_de_champ.clone
        expect(cloned_type_de_champ.stable_id).to eq(type_de_champ.stable_id)
      }
    end

    context 'changing the type_champ from a piece_justificative' do
      context 'when the tdc is piece_justificative' do
        let(:template_double) { double('template', attached?: attached, purge_later: true, blob: double(byte_size: 10, content_type: 'text/plain')) }
        let(:tdc) { create(:type_de_champ_piece_justificative) }

        subject { template_double }

        before do
          allow(tdc).to receive(:piece_justificative_template).and_return(template_double)

          tdc.update(type_champ: target_type_champ)
        end

        context 'when the target type_champ is not pj' do
          let(:target_type_champ) { TypeDeChamp.type_champs.fetch(:text) }

          context 'calls template.purge_later when a file is attached' do
            let(:attached) { true }

            it { is_expected.to have_received(:purge_later) }
          end

          context 'does not call template.purge_later when no file is attached' do
            let(:attached) { false }

            it { is_expected.not_to have_received(:purge_later) }
          end
        end

        context 'when the target type_champ is pj' do
          let(:target_type_champ) { TypeDeChamp.type_champs.fetch(:piece_justificative) }

          context 'does not call template.purge_later when a file is attached' do
            let(:attached) { true }

            it { is_expected.not_to have_received(:purge_later) }
          end
        end
      end
    end

    describe 'changing the type_champ clears referentiel_id' do
      let(:csv_referentiel) { create(:csv_referentiel) }
      let(:tdc) { create(:type_de_champ_drop_down_list, referentiel: csv_referentiel) }

      context 'from drop_down_list to referentiel' do
        before { tdc.update(type_champ: TypeDeChamp.type_champs.fetch(:referentiel)) }

        it { expect(tdc.referentiel_id).to be_nil }
      end

      context 'from drop_down_list to text' do
        before { tdc.update(type_champ: TypeDeChamp.type_champs.fetch(:text)) }

        it { expect(tdc.referentiel_id).to be_nil }
      end

      context 'from drop_down_list to multiple_drop_down_list (both use csv referentiel)' do
        before { tdc.update(type_champ: TypeDeChamp.type_champs.fetch(:multiple_drop_down_list)) }

        it { expect(tdc.referentiel_id).to be_nil }
      end
    end

    describe 'changing the type_champ from a drop_down_list' do
      let(:tdc) { create(:type_de_champ_drop_down_list).becomes_type(target_type_champ) }

      before do
        tdc.update(type_champ: target_type_champ)
      end

      context 'when the target type_champ is not drop_down_list' do
        let(:target_type_champ) { TypeDeChamp.type_champs.fetch(:text) }

        it do
          expect(tdc.options['drop_down_options']).to be_present
          expect(tdc.options['drop_down_options']).to eq(["val1", "val2", "val3"])
        end
      end

      context 'when the target type_champ is linked_drop_down_list' do
        let(:target_type_champ) { TypeDeChamp.type_champs.fetch(:linked_drop_down_list) }

        it do
          expect(tdc.drop_down_options).to be_present
          expect(tdc.drop_down_options).to eq(['--Fromage--', 'bleu de sassenage', 'picodon', '--Dessert--', 'éclair', 'tarte aux pommes'])
        end
      end

      context 'when the target type_champ is multiple_drop_down_list' do
        let(:target_type_champ) { TypeDeChamp.type_champs.fetch(:multiple_drop_down_list) }

        it do
          expect(tdc.drop_down_options).to be_present
          expect(tdc.drop_down_options).to eq(["val1", "val2", "val3"])
        end
      end
    end

    context "runs the STI subclass validations" do
      subject { create(:type_de_champ_textarea).tap { _1.character_limit = '42' } }

      it do
        is_expected.to be_an_instance_of(TypesDeChamp::TextareaTypeDeChamp)
        is_expected.to be_invalid
        expect(subject.errors[:character_limit]).to be_present
      end
    end
  end

  describe 'dom ids' do
    include ActionView::RecordIdentifier

    # the factories give a type de champ its id as stable_id
    let(:type_de_champ) { TypesDeChamp::TextTypeDeChamp.new(id: 7, stable_id: 42) }

    it 'follow the stable_id, whatever the type' do
      expect(dom_id(type_de_champ)).to eq('type_de_champ_42')
      expect(dom_id(type_de_champ, :type_de_champ_editor)).to eq('type_de_champ_editor_type_de_champ_42')
    end
  end

  describe '#becomes_type' do
    it 'runs the target type validations instead of the source ones' do
      tdc = create(:type_de_champ_textarea)
      tdc.update_column(:options, { 'character_limit' => '42' })
      tdc = TypeDeChamp.find(tdc.id)

      expect(tdc).to be_invalid
      expect(tdc.becomes_type('text').update(type_champ: 'text')).to be true
    end

    it 'runs the target type callbacks, persisting the formatted default options' do
      tdc = create(:type_de_champ_text)

      morphed = tdc.becomes_type('formatted')
      morphed.update!(type_champ: 'formatted')

      expect(morphed).to be_an_instance_of(TypesDeChamp::FormattedTypeDeChamp)
      expect(morphed.reload.formatted_mode).to eq('simple')
    end
  end

  describe 'piece_justificative nature and options' do
    describe '#pj_auto_purge?' do
      it 'is true for titre_identite' do
        tdc = create(:type_de_champ_piece_justificative, nature: 'titre_identite')
        expect(tdc.pj_auto_purge?).to be true
      end

      it 'reflects the option otherwise' do
        tdc = create(:type_de_champ_piece_justificative, pj_auto_purge: '1')
        expect(tdc.pj_auto_purge?).to be true
        tdc2 = create(:type_de_champ_piece_justificative, pj_auto_purge: '0')
        expect(tdc2.pj_auto_purge?).to be false
      end
    end
  end

  describe "validate_regexp" do
    let(:tdc) { create(:type_de_champ_formatted, expression_reguliere:, expression_reguliere_exemple_text:) }
    subject { tdc.invalid_regexp? }

    context "expression_reguliere and bad example" do
      let(:expression_reguliere_exemple_text) { "01234567" }
      let(:expression_reguliere) { "[A-Z]+" }

      it "should add only one error message" do
        expect(subject).to be_truthy
        expect(tdc.errors.messages[:expression_reguliere_exemple_text].size).to eq(1)

        tdc.invalid_regexp?

        expect(tdc.errors.messages[:expression_reguliere_exemple_text].size).to eq(1)
      end
    end

    context "Bad expression_reguliere" do
      let(:expression_reguliere_exemple_text) { "0123456789" }
      let(:expression_reguliere) { "(" }

      it "should add error message" do
        expect(subject).to be_truthy
        expect(tdc.errors.messages[:expression_reguliere]).to be_present
      end
    end
  end

  describe '#drop_down_options' do
    let(:type_de_champ) { create(:type_de_champ_drop_down_list) }

    it "splits input and normalizes spaces" do
      type_de_champ.drop_down_options_from_text = nil
      expect(type_de_champ.drop_down_options).to eq([])

      type_de_champ.drop_down_options_from_text = "\n\r"
      expect(type_de_champ.drop_down_options).to eq([])

      type_de_champ.drop_down_options_from_text = " 1  /   2 \r\n 3    4\r\n   "
      expect(type_de_champ.drop_down_options).to eq(['1 / 2', '3 4'])
    end

    it "normalizes on direct assignment" do
      type_de_champ.drop_down_options = ["  foo   bar  ", "", "   ", "baz"]
      expect(type_de_champ.drop_down_options).to eq(["foo bar", "baz"])
    end

    it "normalizes on update!" do
      type_de_champ.update!(drop_down_options: ["  foo   bar  ", "baz   qux", ""])
      expect(type_de_champ.reload.drop_down_options).to eq(["foo bar", "baz qux"])
    end
  end

  describe '#public_only' do
    let(:procedure) { create(:procedure, :with_type_de_champ, :with_type_de_champ_private) }

    it 'partition public and private' do
      expect(procedure.active_revision.public_root_type_de_champs.count).to eq(1)
      expect(procedure.active_revision.private_root_type_de_champs.count).to eq(1)
    end
  end

  describe 'condition' do
    let(:type_de_champ) { create(:type_de_champ) }
    let(:condition) { Logic::Eq.new(Logic::Constant.new(true), Logic::Constant.new(true)) }

    it 'saves and reload the condition' do
      type_de_champ.update(condition: condition)
      type_de_champ.reload
      expect(type_de_champ.condition).to eq(condition)
    end
  end

  describe '#prefillable?' do
    shared_examples 'a prefillable type de champ' do |factory|
      it { expect(build(factory).prefillable?).to eq(true) }
    end

    shared_examples 'a non-prefillable type de champ' do |factory|
      it { expect(build(factory).prefillable?).to eq(false) }
    end

    it_behaves_like "a prefillable type de champ", :type_de_champ_text
    it_behaves_like "a prefillable type de champ", :type_de_champ_textarea
    it_behaves_like "a prefillable type de champ", :type_de_champ_decimal_number
    it_behaves_like "a prefillable type de champ", :type_de_champ_integer_number
    it_behaves_like "a prefillable type de champ", :type_de_champ_email
    it_behaves_like "a prefillable type de champ", :type_de_champ_phone
    it_behaves_like "a prefillable type de champ", :type_de_champ_date
    it_behaves_like "a prefillable type de champ", :type_de_champ_datetime
    it_behaves_like "a prefillable type de champ", :type_de_champ_civilite
    it_behaves_like "a prefillable type de champ", :type_de_champ_pays
    it_behaves_like "a prefillable type de champ", :type_de_champ_regions
    it_behaves_like "a prefillable type de champ", :type_de_champ_departements
    it_behaves_like "a prefillable type de champ", :type_de_champ_communes
    it_behaves_like "a prefillable type de champ", :type_de_champ_address
    it_behaves_like "a prefillable type de champ", :type_de_champ_carte
    it_behaves_like "a prefillable type de champ", :type_de_champ_yes_no
    it_behaves_like "a prefillable type de champ", :type_de_champ_checkbox
    it_behaves_like "a prefillable type de champ", :type_de_champ_drop_down_list
    it_behaves_like "a prefillable type de champ", :type_de_champ_repetition
    it_behaves_like "a prefillable type de champ", :type_de_champ_multiple_drop_down_list
    it_behaves_like "a prefillable type de champ", :type_de_champ_epci
    it_behaves_like "a prefillable type de champ", :type_de_champ_dossier_link
    it_behaves_like "a prefillable type de champ", :type_de_champ_siret

    it_behaves_like "a non-prefillable type de champ", :type_de_champ_iban
    it_behaves_like "a non-prefillable type de champ", :type_de_champ_linked_drop_down_list
    it_behaves_like "a non-prefillable type de champ", :type_de_champ_header_section
    it_behaves_like "a non-prefillable type de champ", :type_de_champ_explication
    it_behaves_like "a non-prefillable type de champ", :type_de_champ_piece_justificative
    it_behaves_like "a non-prefillable type de champ", :type_de_champ_rna
    it_behaves_like "a non-prefillable type de champ", :type_de_champ_annuaire_education
  end

  describe 'libelle normalization' do
    it 'strips surrounding whitespace on assignment' do
      expect(build(:type_de_champ, :header_section, libelle: " 2.3 Test").libelle).to eq("2.3 Test")
      expect(build(:type_de_champ, libelle: " fix me ").libelle).to eq("fix me")
    end
  end

  describe '#set_default_libelle' do
    let(:type_de_champ) { create(:type_de_champ, type_champ: :header_section, libelle: libelle) }
    let(:libelle) { nil }

    it { expect(type_de_champ.libelle).to eq("Titre de section") }

    context "when the type champ is changed" do
      before { type_de_champ.update(type_champ: :dossier_link) }

      it { expect(type_de_champ.libelle).to eq("Numéro de dossier déposé sur demarche.numerique.gouv.fr") }

      context "when the libelle is customized" do
        let(:libelle) { "Customized libelle" }

        it { expect(type_de_champ.libelle).to eq("Customized libelle") }
      end
    end
  end

  describe '#dossier_link_procedure_ids=' do
    let(:type_de_champ) { build(:type_de_champ_dossier_link) }

    it 'stores strings as integers' do
      expect(type_de_champ.dossier_link_procedure_ids).to eq([])

      type_de_champ.dossier_link_procedure_ids = ["", "1", "2", "1"]
      expect(type_de_champ.dossier_link_procedure_ids).to eq([1, 2])

      type_de_champ.dossier_link_procedure_ids = nil
      expect(type_de_champ.dossier_link_procedure_ids).to eq([])
    end
  end

  describe '.option_keys' do
    # clean_options keeps these keys and drops the others at publication: a type
    # must never be able to read an option it would lose there.
    it 'lists every option a type can read' do
      unlisted = TypeDeChamp.type_champ_classes.uniq.to_h do |klass|
        [klass.name, Array(klass.stored_attributes[:options]).map(&:to_s) - klass.option_keys.map(&:to_s)]
      end

      expect(unlisted.reject { |_, keys| keys.empty? }).to eq({})
    end
  end

  describe '#clean_options' do
    subject { procedure.published_revision.type_de_champs.first.options }

    let(:procedure) { create(:procedure) }

    context "Header section" do
      let(:type_de_champ) { create(:type_de_champ_header_section, procedure:) }

      before do
        type_de_champ.update!(options: { 'header_section_level' => '1', 'key' => 'value' })
        procedure.publish_revision!(procedure.administrateurs.first)
      end

      it 'keeping only the header_section_level' do
        is_expected.to eq({ 'header_section_level' => '1' })
      end
    end

    context "Explication" do
      let(:type_de_champ) { create(:type_de_champ_explication, procedure:) }

      before do
        type_de_champ.update!(options: { 'collapsible_explanation_enabled' => '1', 'collapsible_explanation_text' => 'hello', 'key' => 'value' })
        procedure.publish_revision!(procedure.administrateurs.first)
      end

      it 'keeping only the collapsible_explanation keys' do
        is_expected.to eq({ 'collapsible_explanation_enabled' => '1', 'collapsible_explanation_text' => 'hello' })
      end
    end

    context "Text area" do
      let(:type_de_champ) { create(:type_de_champ_textarea, procedure:) }

      before do
        type_de_champ.update!(options: { 'character_limit' => '400', 'key' => 'value' })
        procedure.publish_revision!(procedure.administrateurs.first)
      end

      it 'keeping only the character limit' do
        is_expected.to eq({ 'character_limit' => '400' })
      end
    end

    context "Carte" do
      let(:type_de_champ) { create(:type_de_champ_carte, procedure:) }

      before do
        type_de_champ.update!(options: { 'unesco' => '0', 'key' => 'value' })
        procedure.publish_revision!(procedure.administrateurs.first)
      end

      it 'keeping only the layers' do
        is_expected.to eq({ 'unesco' => '0' })
      end
    end

    context "Simple drop down_list" do
      let(:type_de_champ) { create(:type_de_champ_drop_down_list, procedure:) }

      before do
        type_de_champ.update!(options: { 'drop_down_other' => '0', 'drop_down_options' => ['Premier choix', 'Deuxième choix'], 'key' => 'value' })
        procedure.publish_revision!(procedure.administrateurs.first)
      end

      it 'keeping only the drop_down_other and drop_down_options' do
        is_expected.to eq({ 'drop_down_other' => '0', 'drop_down_options' => ['Premier choix', 'Deuxième choix'] })
      end
    end

    context "Multiple drop down_list" do
      let(:type_de_champ) { create(:type_de_champ_multiple_drop_down_list, procedure:) }

      before do
        type_de_champ.update!(options: { 'drop_down_options' => ['Premier choix', 'Deuxième choix'], 'key' => 'value' })
        procedure.publish_revision!(procedure.administrateurs.first)
      end

      it 'keeping only the drop_down_options' do
        is_expected.to eq({ 'drop_down_options' => ['Premier choix', 'Deuxième choix'] })
      end
    end

    context "Linked drop down list" do
      let(:type_de_champ) { create(:type_de_champ_linked_drop_down_list, procedure:) }

      before do
        type_de_champ.update!(options: { 'drop_down_options' => ['--Fromage--', 'bleu de sassenage', 'picodon', '--Dessert--', 'éclair', 'tarte aux pommes'], 'key' => 'value' })
        procedure.publish_revision!(procedure.administrateurs.first)
      end

      it 'keeping only the drop_down_options' do
        is_expected.to eq({ 'drop_down_options' => ['--Fromage--', 'bleu de sassenage', 'picodon', '--Dessert--', 'éclair', 'tarte aux pommes'] })
      end
    end

    context "Integer number" do
      let(:type_de_champ) { create(:type_de_champ_integer_number, procedure:) }

      before do
        type_de_champ.update!(options: { "positive_number" => "1", "range_number" => '1', "min_number" => '2', "max_number" => '18' })
        procedure.publish_revision!(procedure.administrateurs.first)
      end

      it 'keeping the positive number options' do
        is_expected.to eq({ "positive_number" => "1", "range_number" => '1', "min_number" => '2', "max_number" => '18' })
      end
    end

    context "Decimal number" do
      let(:type_de_champ) { create(:type_de_champ_decimal_number, procedure:) }

      before do
        type_de_champ.update!(options: { "positive_number" => "1", "range_number" => '1', "min_number" => '2.5', "max_number" => '18' })
        procedure.publish_revision!(procedure.administrateurs.first)
      end

      it 'keeping the positive number options' do
        is_expected.to eq({ "positive_number" => "1", "range_number" => '1', "min_number" => '2.5', "max_number" => '18' })
      end
    end

    context "Date with birthdate" do
      let(:type_de_champ) { create(:type_de_champ_date, procedure:) }

      before do
        type_de_champ.update!(options: { 'birthdate' => '1', 'key' => 'value' })
        procedure.publish_revision!(procedure.administrateurs.first)
      end

      it 'keeping only the date options including birthdate' do
        is_expected.to eq({ 'birthdate' => '1' })
      end
    end

    context "Piece justificative" do
      let(:type_de_champ) { create(:type_de_champ_piece_justificative, procedure:) }

      before do
        type_de_champ.update!(options: { 'old_pj' => '123', 'skip_pj_validation' => '1', 'skip_content_type_pj_validation' => '1', 'key' => 'value' })
        procedure.publish_revision!(procedure.administrateurs.first)
      end

      it 'keeping only the old_pj, skip_validation_pj and skip_content_type_pj_validation' do
        is_expected.to eq({ 'old_pj' => '123', 'skip_pj_validation' => '1', 'skip_content_type_pj_validation' => '1' })
      end
    end

    context "Champ formaté simple" do
      let(:type_de_champ) { create(:type_de_champ_formatted, procedure:) }

      before do
        type_de_champ.update!(options: { 'formatted_mode' => 'simple', 'letters_accepted' => "1", 'numbers_accepted' => '1', "special_characters_accepted" => "0", 'min_character_length' => "4", 'max_character_length' => "5", "key" => "value" })
        procedure.publish_revision!(procedure.administrateurs.first)
      end

      it 'keeping only the formatted mode, letters_accepted, numbers_accepted, special_characters_accepted' do
        is_expected.to eq({ 'formatted_mode' => 'simple', 'letters_accepted' => "1", 'numbers_accepted' => '1', "special_characters_accepted" => "0", 'min_character_length' => "4", 'max_character_length' => "5" })
      end
    end

    context "Champ formaté avancé" do
      let(:type_de_champ) { create(:type_de_champ_formatted, procedure:) }

      before do
        type_de_champ.update!(options: { 'formatted_mode' => 'advanced', 'expression_reguliere' => '\d{9}', 'expression_reguliere_error_message' => 'error', 'expression_reguliere_exemple_text' => '123456789', 'key' => 'value' })
        procedure.publish_revision!(procedure.administrateurs.first)
      end

      it 'keeping only the expression_reguliere, expression_reguliere_error_message and expression_reguliere_exemple_text' do
        is_expected.to eq({ 'formatted_mode' => 'advanced', 'expression_reguliere' => '\d{9}', 'expression_reguliere_error_message' => 'error', 'expression_reguliere_exemple_text' => '123456789' })
      end
    end

    context 'Champ referentiel' do
      let(:procedure) { create(:procedure, public_type_de_champs:) }
      let(:public_type_de_champs) { [{ type: :referentiel, referentiel: }] }
      let(:referentiel) { create(:api_referentiel, :exact_match, :with_exact_match_response) }
      let(:type_de_champ) { procedure.draft_revision.type_de_champs.first }

      before do
        type_de_champ.update!(options: { 'referentiel_mapping' => { 'kikoo' => 'lol' } })
        procedure.publish_revision!(procedure.administrateurs.first)
      end

      it 'keeping only the expression_reguliere, expression_reguliere_error_message and expression_reguliere_exemple_text' do
        is_expected.to eq({ 'referentiel_mapping' => { 'kikoo' => 'lol' } })
      end
    end

    context 'Champ pre_rempli' do
      let(:type_de_champ) { create(:type_de_champ_pre_rempli, procedure:) }

      before do
        type_de_champ.update!(options: { 'drop_down_options' => ['opt1', 'opt2'], 'pre_rempli_hidden' => '1', 'key' => 'value' })
        procedure.publish_revision!(procedure.administrateurs.first)
      end

      it 'keeping only drop_down_options and pre_rempli_hidden' do
        is_expected.to eq({ 'drop_down_options' => ['opt1', 'opt2'], 'pre_rempli_hidden' => '1' })
      end
    end
  end

  describe 'champ_value with cast' do
    let(:procedure) { create(:procedure, public_type_de_champs: [{ type: type_champ }]) }
    let(:dossier) { create(:dossier, procedure:) }
    let(:type_champ) { :text }
    let(:last_write_type_champ) { :text }
    let(:champ_value) { 'hello' }
    let(:champ_type) { TypeDeChamp.type_champ_to_champ_class_name(last_write_type_champ.to_s) }
    let(:type_de_champ) { procedure.active_revision.type_de_champs.first }
    let(:champ) { dossier.champ_data.first }

    subject { champ.update_columns(type: champ_type, value: champ_value); type_de_champ.champ_value(champ) }

    it { expect(subject).to eq('hello') }

    context 'text -> integer_number' do
      let(:last_write_type_champ) { :text }
      let(:type_champ) { :integer_number }

      it { expect(subject).to eq('hello') }
    end

    context 'integer_number -> text' do
      let(:last_write_type_champ) { :integer_number }
      let(:type_champ) { :text }
      let(:champ_value) { '42' }

      it { expect(subject).to eq('42') }
    end

    context 'integer_number -> decimal_number' do
      let(:last_write_type_champ) { :integer_number }
      let(:type_champ) { :decimal_number }
      let(:champ_value) { '42' }

      it { expect(subject).to eq('42') }
    end

    context 'decimal_number -> integer_number' do
      let(:last_write_type_champ) { :decimal_number }
      let(:type_champ) { :integer_number }
      let(:champ_value) { '42.1' }

      it { expect(subject).to eq('42.1') }
    end

    context 'decimal_number -> text' do
      let(:last_write_type_champ) { :decimal_number }
      let(:type_champ) { :text }
      let(:champ_value) { '42.1' }

      it { expect(subject).to eq('42.1') }
    end

    context 'drop_down_list -> multiple_drop_down_list' do
      let(:last_write_type_champ) { :drop_down_list }
      let(:type_champ) { :multiple_drop_down_list }
      let(:champ_value) { type_de_champ.drop_down_options.first }

      it { expect(subject).to eq(champ_value) }
    end

    context 'drop_down_list -> text' do
      let(:last_write_type_champ) { :drop_down_list }
      let(:type_champ) { :text }
      let(:champ_value) { 'val1' }

      it { expect(subject).to eq(champ_value) }
    end

    context 'multiple_drop_down_list -> drop_down_list' do
      let(:last_write_type_champ) { :multiple_drop_down_list }
      let(:type_champ) { :drop_down_list }
      let(:champ_value) { type_de_champ.drop_down_options.to_json }

      it { expect(subject).to eq(type_de_champ.drop_down_options.first) }
    end

    context 'multiple_drop_down_list -> text' do
      let(:last_write_type_champ) { :multiple_drop_down_list }
      let(:type_champ) { :text }
      let(:champ_value) { '["val1", "val2"]' }

      it { expect(subject).to eq("val1, val2") }
    end

    context 'text -> formatted' do
      let(:last_write_type_champ) { :text }
      let(:type_champ) { :formatted }

      it { expect(subject).to eq('hello') }
    end

    context 'formatted -> text' do
      let(:last_write_type_champ) { :formatted }
      let(:type_champ) { :text }

      it { expect(subject).to eq('hello') }
    end

    context 'formatted -> textarea' do
      let(:last_write_type_champ) { :formatted }
      let(:type_champ) { :textarea }

      it { expect(subject).to eq('hello') }
    end

    context 'text -> textarea' do
      let(:last_write_type_champ) { :text }
      let(:type_champ) { :textarea }

      it { expect(subject).to eq('hello') }
    end

    context 'text -> pre_rempli' do
      let(:last_write_type_champ) { :text }
      let(:type_champ) { :pre_rempli }

      it { expect(subject).to eq('hello') }
    end

    context 'drop_down_list -> pre_rempli' do
      let(:last_write_type_champ) { :drop_down_list }
      let(:type_champ) { :pre_rempli }
      let(:champ_value) { 'option1' }

      it { expect(subject).to eq('option1') }
    end

    context 'pre_rempli -> text' do
      let(:last_write_type_champ) { :pre_rempli }
      let(:type_champ) { :text }

      it { expect(subject).to eq('hello') }
    end
  end

  describe '#reset_repetition_limits_if_disabled' do
    let(:procedure) { create(:procedure) }
    let(:tdc) { create(:type_de_champ_repetition, procedure:, limit_repetitions: '1', min_repetitions: '1', max_repetitions: '3') }

    context "when limit_repetitions is disabled" do
      before { tdc.update!(limit_repetitions: '0') }

      it "set min_repetitions to nil" do
        expect(tdc.reload.min_repetitions).to be_nil
      end

      it "set max_repetitions to nil" do
        expect(tdc.reload.max_repetitions).to be_nil
      end
    end
  end

  describe '#ocr_compatible?' do
    subject { type_de_champ.ocr_compatible? }

    let(:type_de_champ) { build(:type_de_champ_piece_justificative, nature:) }

    ['rib', 'justificatif_domicile', 'avis_impot'].each do |ocr_nature|
      context "when nature is #{ocr_nature}" do
        let(:nature) { ocr_nature }

        it { is_expected.to be(true) }
      end
    end

    ['titre_identite', 'non_specifie'].each do |other_nature|
      context "when nature is #{other_nature}" do
        let(:nature) { other_nature }

        it { is_expected.to be(false) }
      end
    end
  end

  describe 'editor menu' do
    it 'places and illustrates every type' do
      expect(TypeDeChamp::MENU_ORDER).to match_array(TypeDeChamp.type_champs.values)
      TypeDeChamp.type_champ_classes.each do |klass|
        expect(TypeDeChamp::CATEGORIES).to include(klass.category), "#{klass} has no category"
        expect(klass.icon).to be_present, "#{klass} has no icon"
      end
    end
  end

  context 'when a repetition holds types de champ' do
    let(:procedure) { create(:procedure, public_type_de_champs: [{ type: :repetition, libelle: 'held', children: [{ type: :text }] }, { type: :repetition, libelle: 'empty' }]) }
    let(:held) { procedure.draft_revision.public_root_type_de_champs.first }
    let(:empty) { procedure.draft_revision.public_root_type_de_champs.second }

    it 'keeps its type, and is removed all the same' do
      expect(held.type_change_locked?).to be(true)
      expect(held.type_change_locked_message).to eq(I18n.t("activerecord.errors.type_de_champ.locked.update.repetition_holding_champs", type_de_champ: 'held'))
      expect(held.type_champ_locked?).to be(false)
      expect(held.deletion_locked_message).to be_nil
    end

    it 'changes type when it holds nothing' do
      expect(empty.type_change_locked?).to be(false)
      expect(empty.type_change_locked_message).to be_nil
    end
  end

  context 'when a reference dataset url mentions a field' do
    let(:procedure) { create(:procedure, public_type_de_champs: [{ type: :text, stable_id: 100 }, { type: :text, stable_id: 101 }, { type: :referentiel, stable_id: 200 }]) }
    let(:revision) { procedure.draft_revision }

    before do
      revision.type_de_champs.find { it.stable_id == 200 }.update!(referentiel: create(:api_referentiel, :exact_match, mentioned_stable_id: 100))
    end

    describe '#type_champ_locked?' do
      it 'locks a field used in a reference dataset url' do
        expect(revision.type_de_champ(100).type_champ_locked?).to be(true)
      end

      it 'does not lock a field the reference dataset does not use' do
        expect(revision.type_de_champ(101).type_champ_locked?).to be(false)
      end
    end

    describe '#type_champ_lock_reason' do
      it 'is the reference dataset for a field used in its url' do
        expect(revision.type_de_champ(100).type_champ_lock_reason).to eq(:used_by_referentiel_urls)
      end

      it 'is nil for a field nothing uses' do
        expect(revision.type_de_champ(101).type_champ_lock_reason).to be_nil
      end
    end

    describe '#type_change_locked_message' do
      it 'says the field is used by a reference dataset' do
        type_de_champ = revision.type_de_champ(100)
        expect(type_de_champ.type_change_locked_message).to eq(I18n.t("activerecord.errors.type_de_champ.locked.update.used_by_referentiel_urls", type_de_champ: type_de_champ.libelle))
      end

      it 'is nil for a field nothing uses' do
        expect(revision.type_de_champ(101).type_change_locked_message).to be_nil
      end
    end

    describe '#deletion_locked_message' do
      it 'says the field is used by a reference dataset' do
        type_de_champ = revision.type_de_champ(100)
        expect(type_de_champ.deletion_locked_message).to eq(I18n.t("activerecord.errors.type_de_champ.locked.destroy.used_by_referentiel_urls", type_de_champ: type_de_champ.libelle))
      end

      it 'is nil for a field nothing uses' do
        expect(revision.type_de_champ(101).deletion_locked_message).to be_nil
      end
    end

    describe '#referentiel_type_de_champ_using_url' do
      it 'returns the referentiel field whose url mentions the field' do
        expect(revision.type_de_champ(100).referentiel_type_de_champ_using_url.stable_id).to eq(200)
      end

      it 'returns nil for a field no reference dataset url mentions' do
        expect(revision.type_de_champ(101).referentiel_type_de_champ_using_url).to be_nil
      end
    end
  end

  describe '#prefill_targets' do
    let(:procedure) do
      create(:procedure,
             public_type_de_champs: [
               { libelle: 'p1' },
               { libelle: 'p2' },
               {
                 type: :repetition, libelle: 'p3', children: [
                   { libelle: 'p3.1' },
                   { libelle: 'p3.2' },
                 ],
               },
             ],
             private_type_de_champs: [
               { libelle: 'a1' },
               { libelle: 'a2' },
             ])
    end

    subject { procedure.draft_revision.type_de_champs.find { it.libelle == from }.prefill_targets.map(&:libelle) }

    context 'from a public champ at root' do
      let(:from) { 'p1' }

      it 'takes the public types de champ after it, a repetition bringing its children, plus every annotation' do
        expect(subject).to eq(['p2', 'p3', 'p3.1', 'p3.2', 'a1', 'a2'])
      end
    end

    context 'from a public champ inside a repetition' do
      let(:from) { 'p3.1' }

      it 'stays within its own row, plus every annotation' do
        expect(subject).to eq(['p3.2', 'a1', 'a2'])
      end
    end

    context 'from an annotation' do
      let(:from) { 'a1' }

      # p1 est avant l'annotation dans son propre bloc : sa position ne doit pas
      # être comparée à celle de l'annotation, qui vit dans l'autre bloc.
      it 'takes every public champ, whatever its position' do
        expect(subject).to eq(['p1', 'p2', 'p3', 'p3.1', 'p3.2', 'a2'])
      end
    end
  end

  describe '#upper_type_de_champs' do
    let(:procedure) do
      create(:procedure,
             public_type_de_champs: [
               { libelle: 'l1' },
               { type: :repetition, libelle: 'l2', children: [{ libelle: 'l2.1' }, { libelle: 'l2.2' }] },
             ],
             private_type_de_champs: [
               { libelle: 'a1' },
               { type: :repetition, libelle: 'a2', children: [{ libelle: 'a2.1' }, { libelle: 'a2.2' }] },
             ])
    end

    subject { procedure.draft_revision.type_de_champs.find { it.libelle == from }.upper_type_de_champs.map(&:libelle) }

    context 'inside a repetition' do
      let(:from) { 'l2.2' }

      it { is_expected.to eq(['l2.1', 'l1']) }
    end

    context 'from an annotation' do
      let(:from) { 'a2' }

      it 'takes the form outside its repetitions' do
        is_expected.to eq(['a1', 'l1', 'l2'])
      end
    end

    context 'from an annotation inside a repetition' do
      let(:from) { 'a2.2' }

      it 'takes the form once' do
        is_expected.to eq(['a2.1', 'a1', 'l1', 'l2'])
      end
    end
  end

  describe '#alternate_headings' do
    include Logic

    let_it_be(:procedure) do
      condition = ds_eq(constant(true), constant(true))
      create(:procedure, public_type_de_champs: [
        { type: :header_section, level: 1, libelle: 'h0' },
        { type: :header_section, level: 1, libelle: 'h1', condition: },
        { type: :header_section, level: 1, libelle: 'h2', condition: },
        { type: :text, libelle: 't' },
        { type: :header_section, level: 1, libelle: 'h3', condition: },
        { type: :header_section, level: 1, libelle: 'h4', condition: },
      ])
    end

    def type_de_champ(libelle) = procedure.draft_revision.type_de_champs.find { it.libelle == libelle }

    it 'takes the empty header sections under a condition right before a section' do
      expect(type_de_champ('h2').alternate_headings.map(&:libelle)).to eq(['h1'])
      expect(type_de_champ('h1').alternate_heading_for.libelle).to eq('h2')
    end

    it 'stops at a header section without condition' do
      expect(type_de_champ('h0').alternate_heading_for).to be_nil
    end

    it 'leaves out the ones before a section holding nothing' do
      expect(type_de_champ('h3').alternate_heading_for).to be_nil
      expect(type_de_champ('h4').alternate_headings).to be_empty
    end
  end

  describe '#condition_source_type_de_champs' do
    let(:procedure) do
      create(:procedure,
             public_type_de_champs: [
               { libelle: 'l1' },
               { type: :repetition, libelle: 'l2', children: [{ libelle: 'l2.1' }, { libelle: 'l2.2' }] },
             ],
             private_type_de_champs: (1..6).map { { libelle: "a#{it}" } })
    end
    let(:annotations) { (1..6).map { "a#{it}" } }

    def sources(libelle) = procedure.draft_revision.type_de_champs.find { it.libelle == libelle }.condition_source_type_de_champs.map(&:libelle)

    context 'when the flag is off' do
      it { expect(sources('l2')).to eq(['l1']) }
    end

    context 'when the flag is on' do
      before { Flipper.enable(:annotation_condition_champs_public, procedure) }

      it 'sees every annotation from the first public position' do
        expect(sources('l1')).to eq(annotations)
      end

      it 'sees each annotation once from a repetition child' do
        expect(sources('l2.2')).to eq(['l2.1', 'l1', *annotations])
      end

      it 'leaves upper_type_de_champs, read by the referentiel URL tags, unchanged' do
        expect(procedure.draft_revision.type_de_champs.find { it.libelle == 'l2.2' }.upper_type_de_champs.map(&:libelle)).to eq(['l2.1', 'l1'])
      end
    end
  end
end
