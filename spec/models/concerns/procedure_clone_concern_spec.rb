# frozen_string_literal: true

describe ProcedureCloneConcern, type: :model do
  describe 'clone' do
    let(:service) { services.default }
    let(:procedure) do
      create(:procedure,
        administrateurs: [administrateurs.default],
        email_passe_en_instruction: email_passe_en_instruction,
        service: service,
        opendata: opendata,
        duree_conservation_etendue_par_ds: true,
        duree_conservation_dossiers_dans_ds: Procedure::OLD_MAX_DUREE_CONSERVATION,
        max_duree_conservation_dossiers_dans_ds: Procedure::OLD_MAX_DUREE_CONSERVATION,
        attestation_acceptation_template: build(:attestation_template, logo: logo, signature: signature),
        attestation_refus_template: build(:attestation_template, kind: 'refus'),
        public_type_de_champs:,
        private_type_de_champs:,
        web_hook_url: 'https://callback.exemple.fr/',
        api_particulier_token: JWT.encode({ exp: 2.months.from_now.to_i }, nil, 'none'),
        estimated_dossiers_count: 4,
        template: true)
    end
    let(:public_type_de_champs) { [{}, {}, { type: :drop_down_list }, { type: :piece_justificative }, { type: :repetition, children: [{}] }] }
    let(:private_type_de_champs) { [{}, {}, { type: :drop_down_list }, { type: :repetition, children: [{}] }] }
    let(:type_de_champ_repetition) { procedure.draft_revision.public_root_type_de_champs.last }
    let(:type_de_champ_private_repetition) { procedure.draft_revision.private_root_type_de_champs.last }
    let(:email_passe_en_instruction) { build(:email_passe_en_instruction) }
    let(:from_library) { false }
    let(:opendata) { true }
    let(:administrateur) { procedure.administrateurs.first }
    let(:logo) { Rack::Test::UploadedFile.new('spec/fixtures/files/white.png', 'image/png') }
    let(:signature) { Rack::Test::UploadedFile.new('spec/fixtures/files/black.png', 'image/png') }

    let(:groupe_instructeur_1) do
      # the contact_information factory association would build its own groupe
      # (and procedure): create it against this groupe instead
      create(:groupe_instructeur, procedure: procedure, label: "groupe_1").tap do |groupe|
        create(:contact_information, groupe_instructeur: groupe)
      end
    end
    let(:instructeur_1) { create(:instructeur) }
    let(:instructeur_2) { create(:instructeur) }
    let!(:assign_to_1) { create(:assign_to, procedure: procedure, groupe_instructeur: groupe_instructeur_1, instructeur: instructeur_1) }
    let!(:assign_to_2) { create(:assign_to, procedure: procedure, groupe_instructeur: groupe_instructeur_1, instructeur: instructeur_2) }
    let(:options) do
      {
        clone_attestation_acceptation_template: true,
        clone_attestation_refus_template: true,
        cloned_from_library: from_library,
        clone_presentation: true,
        clone_instructeurs: true,
        clone_email_templates: true,
        clone_champs: true,
        clone_annotations: true,
        clone_api_entreprise_token: true,
      }
    end

    def tag_source_pj_with_old_pj
      pj_tdc = procedure.draft_revision.public_root_type_de_champs.find(&:piece_justificative?)
      pj_tdc.update!(options: pj_tdc.options.merge(old_pj: { stable_id: 1234 }))
    end

    subject do
      @procedure = procedure.clone(options:, admin: administrateur)
      @procedure.save
      @procedure
    end

    it { expect(subject.parent_procedure).to eq(procedure) }

    it 'keeps the old pj information when cloning for the same admin' do
      tag_source_pj_with_old_pj
      pj_tdc = subject.draft_revision.public_root_type_de_champs.find(&:piece_justificative?)
      expect(pj_tdc.reload.options[:old_pj]).to be_present
    end

    it 'keeps the web_hook_url when cloning for the same admin' do
      expect(subject.web_hook_url).to eq('https://callback.exemple.fr/')
    end

    it 'the cloned procedure should not be a template anymore' do
      expect(subject.template).to be_falsey
    end

    it 'keeps the procedure tags' do
      procedure.procedure_tags = [ProcedureTag.create!(name: 'Chasse'), ProcedureTag.create!(name: 'Animaux')]

      expect(subject.reload.procedure_tags.map(&:name)).to contain_exactly('Chasse', 'Animaux')
    end

    it 'attaches the cloned types de champ to the clone' do
      type_de_champ_ids = procedure.draft_revision.type_de_champ_tree.type_de_champ_ids
      TypeDeChamp.where(id: type_de_champ_ids).update_all(procedure_id: procedure.id)

      cloned_type_de_champ_ids = subject.draft_revision.type_de_champ_tree.type_de_champ_ids
      expect(cloned_type_de_champ_ids.size).to eq(11)
      expect(TypeDeChamp.where(id: cloned_type_de_champ_ids).pluck(:procedure_id)).to all(eq(subject.id))
      expect(TypeDeChamp.where(id: type_de_champ_ids).pluck(:procedure_id)).to all(eq(procedure.id))
    end

    describe "should keep groupe instructeurs " do
      it "should clone groupe instructeurs" do
        expect(subject.groupe_instructeurs.size).to eq(2)
        expect(subject.groupe_instructeurs.size).to eq(procedure.groupe_instructeurs.size)
        expect(subject.groupe_instructeurs.where(label: "groupe_1").first).not_to be nil
        expect(subject.defaut_groupe_instructeur_id).to eq(subject.groupe_instructeurs.find_by(label: 'défaut').id)
      end

      it "should clone instructeurs in the groupe" do
        expect(subject.groupe_instructeurs.where(label: "groupe_1").first.instructeurs.map(&:email)).to eq(procedure.groupe_instructeurs.where(label: "groupe_1").first.instructeurs.map(&:email))
      end

      it 'should clone with success a second group instructeur closed' do
        procedure.groupe_instructeurs.last.update(closed: true)

        expect { subject }.not_to raise_error
      end

      it 'should clone groupe instructeur services' do
        expect(procedure.groupe_instructeurs.last.contact_information).not_to eq nil
        expect(subject.groupe_instructeurs.last.contact_information).not_to eq nil
      end
    end

    it 'should reset duree_conservation_etendue_par_ds' do
      expect(subject.duree_conservation_etendue_par_ds).to eq(false)
      expect(subject.duree_conservation_dossiers_dans_ds).to eq(Expired::DEFAULT_DOSSIER_RENTENTION_IN_MONTH)
    end

    context 'type de champ tree' do
      it 'stores the tree of the copies, not the one of the draft' do
        source_tree = procedure.draft_revision.type_de_champ_tree
        tree = subject.draft_revision.reload.read_attribute(:type_de_champ_tree)

        expect(tree.nodes.map(&:stable_id)).to eq(source_tree.nodes.map(&:stable_id))
        type_de_champ_ids, source_type_de_champ_ids = [tree, source_tree].map { it.nodes.map(&:type_de_champ_id) }
        expect(type_de_champ_ids.size).to eq(source_type_de_champ_ids.size)
        expect(type_de_champ_ids & source_type_de_champ_ids).to be_empty
      end

      it 'copies the types de champ of the tree and no other, from the oldest to the latest' do
        # laid out first, created last
        procedure.draft_revision.move_type_de_champ(type_de_champ_repetition.stable_id, 0)
        left_out = procedure.draft_revision.add_type_de_champ(type_champ: :text, libelle: 'removed since')
        procedure.draft_revision.remove_type_de_champ(left_out.stable_id)

        tree = subject.draft_revision.reload.read_attribute(:type_de_champ_tree)

        expect(subject.type_de_champs.ids).to match_array(tree.type_de_champ_ids)
        expect(subject.type_de_champs.order(:id).map(&:stable_id)).to eq(procedure.type_de_champs.where.not(id: left_out).order(:created_at, :id).map(&:stable_id))
      end

      context 'without the annotations' do
        let(:options) { super().merge(clone_annotations: false) }

        it 'leaves them out of the tree, and does not copy them' do
          tree = subject.draft_revision.reload.read_attribute(:type_de_champ_tree)

          expect(tree.public_children).to be_present
          expect(tree.private_children).to be_empty
          expect(subject.type_de_champs.where(private: true)).to be_empty
        end
      end

      context 'without the champs' do
        let(:options) { super().merge(clone_champs: false) }

        it 'leaves them out of the tree, and does not copy them' do
          tree = subject.draft_revision.reload.read_attribute(:type_de_champ_tree)

          expect(tree.public_children).to be_empty
          expect(tree.private_children).to be_present
          expect(subject.type_de_champs.where(private: false)).to be_empty
        end
      end

      context 'for another administrateur' do
        let(:administrateur) { create(:administrateur) }

        it 'leaves the old pj information of the cloned procedure alone' do
          tag_source_pj_with_old_pj
          subject

          pj_tdc = procedure.draft_revision.reload.public_root_type_de_champs.find(&:piece_justificative?)
          expect(pj_tdc.options).to have_key('old_pj')
        end
      end
    end

    it 'should duplicate specific objects with different id' do
      expect(subject.id).not_to eq(procedure.id)

      expect(subject.draft_revision.public_root_type_de_champs.size).to eq(procedure.draft_revision.public_root_type_de_champs.size)
      expect(subject.draft_revision.private_root_type_de_champs.size).to eq(procedure.draft_revision.private_root_type_de_champs.size)

      procedure.draft_revision.public_root_type_de_champs.zip(subject.draft_revision.public_root_type_de_champs).each do |ptc, stc|
        expect(stc).to have_same_attributes_as(ptc)
        expect(stc.revisions).to include(subject.draft_revision)
      end

      public_repetition = type_de_champ_repetition
      cloned_public_repetition = subject.draft_revision.public_root_type_de_champs.find(&:repetition?)
      procedure.draft_revision.type_de_champ(public_repetition.stable_id).flat_children.zip(subject.draft_revision.type_de_champ(cloned_public_repetition.stable_id).flat_children).each do |ptc, stc|
        expect(stc).to have_same_attributes_as(ptc)
        expect(stc.revisions).to include(subject.draft_revision)
      end

      procedure.draft_revision.private_root_type_de_champs.zip(subject.draft_revision.private_root_type_de_champs).each do |ptc, stc|
        expect(stc).to have_same_attributes_as(ptc)
        expect(stc.revisions).to include(subject.draft_revision)
      end

      private_repetition = type_de_champ_private_repetition
      cloned_private_repetition = subject.draft_revision.private_root_type_de_champs.find(&:repetition?)
      procedure.draft_revision.type_de_champ(private_repetition.stable_id).flat_children.zip(subject.draft_revision.type_de_champ(cloned_private_repetition.stable_id).flat_children).each do |ptc, stc|
        expect(stc).to have_same_attributes_as(ptc)
        expect(stc.revisions).to include(subject.draft_revision)
      end

      expect(subject.attestation_acceptation_template.title).to eq(procedure.attestation_acceptation_template.title)
      expect(subject.attestation_refus_template.title).to eq(procedure.attestation_refus_template.title)

      expect(subject.cloned_from_library).to be(false)

      cloned_procedure = subject
      cloned_procedure.parent_procedure_id = nil
      expect(cloned_procedure).to have_same_attributes_as(procedure, except: [
        "path", "draft_revision_id", "service_id", 'estimated_dossiers_count',
        "duree_conservation_etendue_par_ds", "duree_conservation_dossiers_dans_ds", 'max_duree_conservation_dossiers_dans_ds',
        "defaut_groupe_instructeur_id", "template",
      ])
    end

    context 'when public_type_de_champs contains a referentiel' do
      let(:referentiel) { create(:api_referentiel, :exact_match, :with_exact_match_response, :with_authentication_data) }
      let(:stable_id) { 1337 }
      let(:public_type_de_champs) { [{ type: :referentiel, referentiel: referentiel, stable_id: }] }

      context 'when cloned by the same administrateur' do
        let(:administrateur) { procedure.administrateurs.first }

        it 'clones referentiel, does not reuse it' do
          expect { subject }.to change { Referentiel.count }.by(1)
        end

        it 'keeps API keys' do
          expect(subject.draft_revision.public_root_type_de_champs.first.referentiel.authentication_method).to eq(referentiel.authentication_method)
          expect(subject.draft_revision.public_root_type_de_champs.first.referentiel.authentication_data).to eq(referentiel.authentication_data)
        end
      end

      context 'when cloned by another administrateur' do
        let(:administrateur) { create(:administrateur) }

        it 'clones referentiel, does not reuse it' do
          expect { subject }.to change { Referentiel.count }.by(1)
        end

        it 'discards API keys' do
          expect(subject.draft_revision.public_root_type_de_champs.first.referentiel.authentication_data).to eq(nil)
        end
      end
    end

    context 'which is opendata' do
      let(:opendata) { false }
      it 'should keep opendata for same admin' do
        expect(subject.opendata).to be_falsy
      end
    end

    context 'when the procedure is cloned from the library' do
      let(:from_library) { true }

      it 'should set cloned_from_library to true' do
        expect(subject.cloned_from_library).to be(true)
      end

      it 'should set service_id to nil' do
        expect(subject.service).to eq(nil)
      end

      it 'should discard old pj information' do
        tag_source_pj_with_old_pj

        subject.draft_revision.public_root_type_de_champs.each do |stc|
          expect(stc.reload.options[:old_pj]).to be_nil
        end
      end

      it 'should have one administrateur' do
        expect(subject.administrateurs).to eq([administrateur])
      end

      it 'should set ask_birthday to false' do
        expect(subject.ask_birthday?).to eq(false)
      end
    end

    context 'when the procedure is cloned from the library' do
      let(:procedure) { create(:procedure, email_passe_en_instruction: email_passe_en_instruction, service: service, ask_birthday: true) }

      it 'should set ask_birthday to false' do
        expect(subject.ask_birthday?).to eq(false)
      end
    end

    it 'should skips service_id' do
      expect(subject.service).to eq(nil)
    end

    context 'when the procedure is cloned to another administrateur' do
      let(:administrateur) { create(:administrateur) }
      let(:opendata) { false }

      context 'and the procedure does not have a groupe with the defaut label' do
        before do
          procedure.defaut_groupe_instructeur.update!(label: 'another label')
        end

        it "affects the first groupe as the defaut groupe" do
          expect(subject.defaut_groupe_instructeur).to eq(subject.groupe_instructeurs.first)
        end
      end

      it 'should not clone service' do
        expect(subject.service).to eq(nil)
      end

      context 'with groupe instructeur services' do
        it 'should not clone groupe instructeur services' do
          expect(procedure.groupe_instructeurs.last.contact_information).not_to eq nil
          expect(subject.groupe_instructeurs.last.contact_information).to eq nil
        end
      end

      it 'should discard old pj information' do
        tag_source_pj_with_old_pj

        subject.draft_revision.public_root_type_de_champs.each do |stc|
          expect(stc.reload.options[:old_pj]).to be_nil
        end
      end

      it 'should discard specific api_entreprise_token' do
        expect(subject.read_attribute(:api_entreprise_token)).to be_nil
      end

      it 'should reset opendata to true' do
        expect(subject.opendata).to be_truthy
      end

      it 'should have one administrateur' do
        expect(subject.administrateurs).to eq([administrateur])
      end

      it "should discard the existing groupe instructeurs" do
        expect(subject.groupe_instructeurs.size).not_to eq(procedure.groupe_instructeurs.size)
        expect(subject.groupe_instructeurs.where(label: "groupe_1").first).to be nil
      end

      it "should discard the existing token" do
        expect(subject.api_particulier_token?).to be(false)
      end

      it 'should discard the web_hook_url' do
        expect(subject.web_hook_url).to be_nil
      end

      it 'should not route the procedure' do
        expect(subject.routing_enabled).to eq(false)
      end

      it 'should disable instructeur dossier edition' do
        procedure.update!(instructeurs_can_edit_dossiers: true)
        expect(subject.instructeurs_can_edit_dossiers).to eq(false)
      end

      it 'should restrict instructeurs to their email domain' do
        procedure.update!(self_management_restricted_to_email_domain: false)
        expect(subject.self_management_restricted_to_email_domain).to eq(true)
      end

      it 'should have a default groupe instructeur' do
        expect(subject.groupe_instructeurs.size).to eq(1)
        expect(subject.groupe_instructeurs.first.label).to eq(GroupeInstructeur::DEFAUT_LABEL)
        expect(subject.groupe_instructeurs.first.instructeurs.size).to eq(1)
      end
    end

    it 'should duplicate existing email_templates' do
      expect(subject.email_passe_en_instruction.attributes.except("id", "procedure_id", "created_at", "updated_at")).to eq procedure.email_passe_en_instruction.attributes.except("id", "procedure_id", "created_at", "updated_at")
      expect(subject.email_passe_en_instruction.id).not_to eq procedure.email_passe_en_instruction.id
      expect(subject.email_passe_en_instruction.id).not_to be nil
      expect(subject.email_passe_en_instruction.procedure_id).not_to eq procedure.email_passe_en_instruction.procedure_id
      expect(subject.email_passe_en_instruction.procedure_id).not_to be nil
    end

    context 'when the procedure is declarative' do
      before { procedure.update!(declarative_with_state: :accepte) }

      it 'duplicates the customized email templates of the combined email' do
        procedure.custom_email_templates.create!(type: 'Emails::DeposeEtAccepte', subject: 'sujet', body: 'corps')

        expect(subject.custom_email_templates.map(&:type)).to contain_exactly('Emails::PasseEnInstruction', 'Emails::DeposeEtAccepte')
      end
    end

    it 'should not duplicate default email_template' do
      expect(subject.email_depose_or_default.attributes).to eq Emails::Depose.default_for_procedure(subject).attributes
    end

    context 'when an email template references a champ' do
      let(:public_type_de_champs) { [{ libelle: 'Mon champ' }] }

      # the factory saves the template before the draft stores its tree, which names the champ
      before { procedure.email_passe_en_instruction.update!(body: 'Bonjour --Mon champ--') }

      it 'should duplicate it' do
        expect(subject.email_passe_en_instruction.body).to eq('Bonjour --Mon champ--')
      end

      context 'and the champ has been removed since' do
        before { procedure.email_passe_en_instruction.update_column(:body, 'Bonjour --Champ supprimé--') }

        it 'should duplicate it anyway' do
          expect(subject.email_passe_en_instruction.body).to eq('Bonjour --Champ supprimé--')
        end
      end
    end

    context 'when a legacy attestation template references a champ' do
      let(:public_type_de_champs) { [{ libelle: 'Mon champ' }] }

      before { procedure.attestation_acceptation_template.update!(body: 'Bonjour --Mon champ--') }

      it 'should duplicate it' do
        expect(subject.attestation_acceptation_template.body).to eq('Bonjour --Mon champ--')
      end

      context 'and the champ has been removed since' do
        before { procedure.attestation_acceptation_template.update_column(:body, 'Bonjour --Champ supprimé--') }

        it 'should duplicate it anyway' do
          expect(subject.attestation_acceptation_template.body).to eq('Bonjour --Champ supprimé--')
          expect(subject.attestation_acceptation_template).to be_persisted
        end
      end
    end

    context 'when email templates are not cloned' do
      let(:options) { super().merge(clone_email_templates: false) }

      it 'should not duplicate email templates' do
        expect(subject.custom_email_templates).to be_empty
      end

      it 'should send the combined declarative email, like a fresh procedure' do
        procedure.update!(declarative_with_state: :accepte)
        procedure.update!(combined_declarative_email: false)

        expect(subject.combined_declarative_email).to be true
      end
    end

    context 'when the procedure is declarative and kept on the legacy emails' do
      before do
        procedure.update!(declarative_with_state: :accepte)
        procedure.update!(combined_declarative_email: false)
      end

      it 'moves the clone to the combined email, only the depose template being left behind' do
        procedure.custom_email_templates.create!(type: 'Emails::Depose', subject: 'sujet', body: 'corps')
        procedure.custom_email_templates.create!(type: 'Emails::Refuse', subject: 'sujet', body: 'corps')

        expect(subject.email_depose_templates).to be_empty
        expect(subject.email_refuse).to be_present
        expect(subject.combined_declarative_email).to be true
      end
    end

    it 'should not duplicate specific related objects' do
      expect(subject.dossiers).to eq([])
    end

    it "should reset estimated_dossiers_count" do
      expect(subject.estimated_dossiers_count).to eq(0)
    end

    describe 'a clone of a procedure where the condition of a header section hides its title only' do
      before { procedure.update!(section_conditions_enabled: false) }

      # its conditions were written for that
      it { expect(subject).not_to be_section_conditions_enabled }
    end

    describe 'a clone of a procedure keeping the legacy export order' do
      before { procedure.update!(legacy_export_order: true) }

      it { expect(subject).not_to be_legacy_export_order }
    end

    describe 'should not duplicate lien_notice' do
      let(:procedure) { create(:procedure, lien_notice: "http://toto.com") }

      it { expect(subject.lien_notice).to be_nil }
    end

    describe 'links that no longer pass validation' do
      before do
        procedure.update_columns(lien_dpo: 'https://intranet/dpo', web_hook_url: 'http://192.168.1.1/hook')
      end

      it 'drops them instead of failing the clone' do
        expect(subject).to be_persisted
        expect(subject.lien_dpo).to be_nil
        expect(subject.web_hook_url).to be_nil
      end
    end

    describe 'when a new attribute is added to Procedure' do
      it 'the developer should choose what to do with it when cloning' do
        # If this test fails, it is probably because you added an attribute to Procedure model.
        # If so, you have to decide what to do with this new attribute when a procedure is cloned.
        # More information in `app/models/concerns/procedure_clone_concern.rb`.
        expect(procedure.attributes.keys.to_set).to eq(Procedure::MANAGED_ATTRIBUTES.to_set)
      end
    end

    describe 'procedure status is reset' do
      let(:procedure) { create(:procedure, :closed, email_passe_en_instruction: email_passe_en_instruction, service: service, auto_archive_on: 3.weeks.from_now) }

      it 'Not published nor closed' do
        expect(subject.closed_at).to be_nil
        expect(subject.published_at).to be_nil
        expect(subject.unpublished_at).to be_nil
        expect(subject.auto_archive_on).to be_nil
        expect(subject.aasm_state).to eq "brouillon"
        expect(subject.path).not_to be_nil
      end
    end

    it 'should keep type_de_champs ids stable' do
      expect(subject.draft_revision.public_root_type_de_champs.first.id).not_to eq(procedure.draft_revision.public_root_type_de_champs.first.id)
      expect(subject.draft_revision.public_root_type_de_champs.first.stable_id).to eq(procedure.draft_revision.public_root_type_de_champs.first.stable_id)
    end

    it 'should duplicate piece_justificative_template on a type_de_champ' do
      expect(subject.draft_revision.public_root_type_de_champs.find(&:piece_justificative?).piece_justificative_template.attached?).to be_truthy
    end

    context 'with a notice explicative on a type_de_champ' do
      let(:public_type_de_champs) { [{ type: :explication }] }
      let(:explication) { procedure.draft_revision.public_root_type_de_champs.find(&:explication?) }

      before { explication.notice_explicative.attach(io: StringIO.new("notice"), filename: "notice.txt", content_type: "text/plain") }

      it 'should duplicate notice_explicative on a type_de_champ' do
        expect(subject.draft_revision.public_root_type_de_champs.find(&:explication?).notice_explicative.blob).to eq(explication.notice_explicative.blob)
      end
    end

    context 'with a notice attached' do
      let(:procedure) { create(:procedure, :with_notice, email_passe_en_instruction: email_passe_en_instruction, service: service) }

      it 'should duplicate notice' do
        expect(subject.notice.attached?).to be_truthy
        expect(subject.notice.attachment).not_to eq(procedure.notice.attachment)
        expect(subject.notice.attachment.blob).to eq(procedure.notice.attachment.blob)

        subject.notice.attach(logo)
        subject.reload
        procedure.reload

        expect(subject.notice.attached?).to be_truthy
        expect(subject.notice.attachment.blob).not_to eq(procedure.notice.attachment.blob)

        subject.notice.purge
        subject.reload
        procedure.reload

        expect(subject.notice.attached?).to be_falsey
        expect(procedure.notice.attached?).to be_truthy
      end
    end

    context 'with a deliberation attached' do
      let(:procedure) { create(:procedure, :with_deliberation, email_passe_en_instruction: email_passe_en_instruction, service: service) }

      it 'should duplicate deliberation' do
        expect(subject.deliberation.attached?).to be true
      end
    end

    context 'with a default procedure_presentation active' do
      let(:procedure) { create(:procedure) }
      let(:procedure_presentation) { build(:procedure_presentation, assign_to: assign_to) }
      let(:instructeur) { create(:instructeur) }
      let(:assign_to) { create(:assign_to, procedure: procedure, instructeur: instructeur) }

      before do
        procedure.update!(
          admin_default_procedure_presentation_active: true,
          admin_default_procedure_presentation_id: procedure_presentation.id
        )
      end
      it 'should not clone default procedure_presentation attributes ' do
        expect(subject.admin_default_procedure_presentation_active).to be false
        expect(subject.admin_default_procedure_presentation_id).to be nil
      end
    end

    context 'with canonical procedure' do
      let(:canonical_procedure) { create(:procedure) }
      let(:procedure) { create(:procedure, canonical_procedure: canonical_procedure, email_passe_en_instruction: email_passe_en_instruction, service: service) }

      it 'do not clone canonical procedure' do
        expect(subject.canonical_procedure).to be_nil
      end
    end

    context 'with a drop_down_list referentiel' do
      let(:procedure) { create(:procedure, public_type_de_champs:, service:) }
      let(:public_type_de_champs) { [{ type: :drop_down_list, referentiel:, drop_down_mode: 'advanced' }] }
      let(:referentiel) { create(:csv_referentiel, :with_items) }
      let(:drop_down_list) { procedure.draft_revision.public_root_type_de_champs.first }
      let(:cloned_drop_down_list) { subject.draft_revision.public_root_type_de_champs.first }

      it {
        expect(cloned_drop_down_list.drop_down_mode).to eq('advanced')
        expect(cloned_drop_down_list.referentiel_id).to eq(referentiel.id)
        is_expected.to be_valid
      }
    end

    describe 'feature flag' do
      context 'with a feature flag enabled' do
        before do
          Flipper.enable(:dossier_pdf_vide, procedure)
        end

        it 'should enable feature' do
          expect(subject.feature_enabled?(:dossier_pdf_vide)).to be true
          expect(Flipper.feature(:dossier_pdf_vide).enabled_gate_names).to include(:actor)
        end
      end

      context 'with feature flag is fully enabled' do
        before do
          Flipper.enable(:dossier_pdf_vide)
        end

        it 'should not clone feature for actor' do
          expect(subject.feature_enabled?(:dossier_pdf_vide)).to be true
          expect(Flipper.feature(:dossier_pdf_vide).enabled_gate_names).not_to include(:actor)
        end
      end

      context 'with a feature flag enabled by percentage of actors' do
        before do
          Flipper.enable_percentage_of_actors(:dossier_pdf_vide, 50)
          Flipper.enable(:dossier_pdf_vide, procedure)
        end

        it 'should not clone actor gate for percentage-based feature' do
          expect(Flipper.feature(:dossier_pdf_vide).actors_value).not_to include(subject.flipper_id)
        end
      end

      context 'with a feature flag enabled by percentage of time' do
        before do
          Flipper.enable_percentage_of_time(:dossier_pdf_vide, 50)
          Flipper.enable(:dossier_pdf_vide, procedure)
        end

        it 'should not clone actor gate for percentage-based feature' do
          expect(Flipper.feature(:dossier_pdf_vide).actors_value).not_to include(subject.flipper_id)
        end
      end

      context 'with a feature flag disabled' do
        before do
          Flipper.disable(:dossier_pdf_vide, procedure)
        end

        it 'should not enable feature' do
          expect(subject.feature_enabled?(:dossier_pdf_vide)).to be false
        end
      end
    end

    describe 'clonage d’une démarche dont la règle est désactivée' do
      before_all { seed "cases/sva" }

      let(:procedure) { procedures.sva }
      let(:admin) { procedure.administrateurs.first }

      before { procedure.update_column(:sva_svr, procedure.sva_svr.merge('disabled_at' => Time.current.iso8601)) }

      it 'repart sans règle même quand la copie est forcée' do
        clone = procedure.clone(admin:, options: { clone_sva_svr: true })

        expect(clone.sva_svr).to eq({})
      end
    end
  end

  describe 'api tokens following clones' do
    let(:alice) { administrateurs.default }
    let(:bob) { administrateurs.blank }
    let(:source) { procedures.individual.tap { it.administrateurs << bob } }

    def list_token(owner, follows_clones: true)
      APIToken.generate(owner, allowed_procedure_ids: [source.id], follows_clones:).first
    end

    it 'adds the clone to the tokens of the administrateurs it keeps' do
      alice_token = list_token(alice)
      bob_token = list_token(bob)
      still_token = list_token(bob, follows_clones: false)
      other = procedures.brouillon
      elsewhere_token = APIToken.generate(alice, allowed_procedure_ids: [other.id], follows_clones: true).first

      copy = source.clone(admin: bob)

      expect(alice_token.reload.allowed_procedure_ids).to eq([source.id, copy.id])
      expect(bob_token.reload.allowed_procedure_ids).to eq([source.id, copy.id])
      expect(still_token.reload.allowed_procedure_ids).to eq([source.id])
      expect(elsewhere_token.reload.allowed_procedure_ids).to eq([other.id])
    end

    it 'leaves out the tokens of the administrateurs the clone drops' do
      alice_token = list_token(alice)
      bob_token = list_token(bob)

      copy = source.clone(options: { clone_administrateurs: false }, admin: alice)

      expect(alice_token.reload.allowed_procedure_ids).to eq([source.id, copy.id])
      expect(bob_token.reload.allowed_procedure_ids).to eq([source.id])
    end

    it 'leaves out a token whose owner no longer administers the source' do
      carol = create(:administrateur)
      carol_token = list_token(carol)

      source.clone(admin: carol)

      expect(carol_token.reload.allowed_procedure_ids).to eq([source.id])
    end
  end
end
