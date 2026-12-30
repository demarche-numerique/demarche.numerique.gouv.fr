# frozen_string_literal: true

# The cards a stream renders again, besides the one edited
# (Administrateurs::TypesDeChampDependents).
describe Administrateurs::TypesDeChampController, type: :controller do
  include Logic

  let_it_be(:procedure, refind: true) do
    create(:procedure,
           public_type_de_champs: [
             { type: :text, libelle: 'texte', stable_id: 1001 },
             { type: :header_section, level: 1, libelle: 'titre', stable_id: 1002 },
             { type: :integer_number, libelle: 'cible', stable_id: 1003 },
             { type: :yes_no, libelle: 'intermédiaire', stable_id: 1004, condition: greater_than_eq(champ_value(1003), constant(18)) },
             { type: :text, libelle: 'citant', stable_id: 1005, condition: ds_eq(champ_value(1004), constant(true)) },
             { type: :text, libelle: 'contradictoire', stable_id: 1006, condition: ds_and([greater_than_eq(champ_value(1003), constant(18)), less_than(champ_value(1003), constant(10))]) },
             { type: :integer_number, libelle: 'autre', stable_id: 1007 },
             { type: :header_section, level: 2, libelle: 'sous titre', stable_id: 1008 },
             {
               type: :repetition, libelle: 'répétition', stable_id: 1009, children: [
                 { type: :text, libelle: 'enfant', stable_id: 1010, condition: greater_than_eq(champ_value(1003), constant(1)) },
                 { type: :text, libelle: 'enfant libre', stable_id: 1011 },
               ],
             },
             { type: :text, libelle: 'fin', stable_id: 1012 },
           ],
           private_type_de_champs: [
             { type: :yes_no, libelle: 'annotation', stable_id: 1013 },
             { type: :text, libelle: 'annotation suivante', stable_id: 1014 },
           ])
  end

  def rendered = assigns(:morphed).map { it.type_de_champ.libelle }

  def update(stable_id, **type_de_champ)
    patch :update, params: { procedure_id: procedure.id, stable_id:, type_de_champ: }, format: :turbo_stream
  end

  before { sign_in(procedure.administrateurs.first.user) }

  describe 'editing the wording of a champ' do
    it 'renders the cards that name it in their errors, the lists of targets taking its libelle from the template' do
      update(1003, libelle: 'cible renommée')

      expect(rendered).to eq(['cible renommée', 'contradictoire'])
    end

    it 'renders it alone when nothing names it' do
      update(1007, libelle: 'autre renommé')

      expect(rendered).to eq(['autre renommé'])
    end

    it 'renders it alone when its description changes' do
      update(1003, description: 'une description')

      expect(rendered).to eq(['cible'])
    end
  end

  describe 'editing what the conditions read of a champ' do
    it 'renders the cards citing it, and the ones citing those' do
      update(1003, positive_number: '1')

      expect(rendered).to contain_exactly('cible', 'intermédiaire', 'citant', 'contradictoire', 'enfant')
    end
  end

  describe 'a champ that may now be cited' do
    it 'renders the cards below with nothing else to cite, down to the next one that may be cited' do
      update(1001, type_champ: 'yes_no')

      expect(rendered).to eq(['texte', 'titre', 'cible'])
    end
  end

  describe 'editing a header section' do
    it 'renders the header sections below it in its block' do
      update(1002, header_section_level: '2')

      expect(rendered).to eq(['titre', 'sous titre'])
    end
  end

  describe 'creating a champ' do
    def create_after(stable_id, type_champ)
      post :create, params: { procedure_id: procedure.id, type_de_champ: { type_champ:, libelle: 'nouveau', after_stable_id: stable_id } }, format: :turbo_stream
    end

    it 'renders nothing else when it changes nothing below' do
      create_after(1007, 'integer_number')

      expect(rendered).to eq([])
    end

    it 'renders nothing else for a champ no condition may cite, nothing above to cite either' do
      create_after(1001, 'text')

      expect(rendered).to eq([])
    end

    it 'renders the header sections below a header section' do
      create_after(1003, 'header_section')

      expect(rendered).to eq(['sous titre'])
    end
  end

  describe 'removing a champ' do
    it 'renders the cards citing it, and the ones citing those' do
      delete :destroy, params: { procedure_id: procedure.id, stable_id: 1003 }, format: :turbo_stream

      expect(rendered).to contain_exactly('intermédiaire', 'citant', 'contradictoire', 'enfant')
    end

    # what a card shows changes all over the form: the champs it may cite, and
    # the targets of its rows
    describe 'removing the last condition citing the value of a champ' do
      render_views

      before do
        [1004, 1005, 1006, 1010].each { procedure.draft_revision.type_de_champ(it).update!(condition: nil) }
        procedure.draft_revision.type_de_champ(1006).update!(condition: greater_than_eq(champ_value(1003), constant(1)))

        delete :destroy, params: { procedure_id: procedure.id, stable_id: 1006 }, format: :turbo_stream
      end

      it 'renders every card of its side of the form, once' do
        expect(rendered).to contain_exactly('texte', 'titre', 'cible', 'intermédiaire', 'citant', 'autre', 'sous titre', 'répétition', 'fin')
      end

      it 'renders them, and the list of targets, in column mode' do
        template = Nokogiri::HTML(response.parsed_body).at_css("turbo-stream[target='#{TypesDeChampEditor::ConditionTargetsTemplateComponent::ID}'] template")
        targets = Nokogiri::HTML.fragment(template.inner_html).css('option[value]').map { JSON.parse(it['value']) }

        expect(targets.map { it['term'] }.uniq).to eq(['Logic::ChampColumnValue'])
        expect(targets).to include(Logic::ChampColumnValue.new(1003, 'type_de_champ/1003').to_h)
      end
    end
  end

  describe 'removing the one champ the cards below may cite' do
    def destroy(stable_id) = delete :destroy, params: { procedure_id: procedure.id, stable_id: }, format: :turbo_stream

    context 'at the top of the form' do
      let_it_be(:procedure, refind: true) do
        create(:procedure, public_type_de_champs: [
          { type: :header_section, level: 1, libelle: 'titre', stable_id: 1001 },
          { type: :yes_no, libelle: 'oui non', stable_id: 1002 },
          { type: :text, libelle: 'texte', stable_id: 1003 },
          { type: :integer_number, libelle: 'citable', stable_id: 1004 },
          { type: :text, libelle: 'cite citable', stable_id: 1005, condition: greater_than_eq(champ_value(1004), constant(1)) },
        ])
      end

      it 'renders the cards losing « Logique conditionnelle », down to the next one that may be cited' do
        destroy(1002)

        expect(rendered).to eq(['texte', 'citable'])
      end

      it 'does so for a champ just created under the header section' do
        destroy(1002)
        post :create, params: { procedure_id: procedure.id, type_de_champ: { type_champ: 'yes_no', libelle: 'créé', after_stable_id: 1001 } }, format: :turbo_stream
        expect(rendered).to eq(['texte', 'citable'])

        destroy(procedure.draft_revision.reload.type_de_champs.find { it.libelle == 'créé' }.stable_id)

        expect(rendered).to eq(['texte', 'citable'])
      end
    end

    context 'within a repetition' do
      let_it_be(:procedure, refind: true) do
        create(:procedure, public_type_de_champs: [
          { type: :text, libelle: 'texte racine', stable_id: 1001 },
          {
            type: :repetition, libelle: 'répétition', stable_id: 1002, children: [
              { type: :yes_no, libelle: 'enfant oui non', stable_id: 1003 },
              { type: :text, libelle: 'enfant texte', stable_id: 1004 },
              { type: :integer_number, libelle: 'enfant citable', stable_id: 1005 },
              { type: :text, libelle: 'enfant cite citable', stable_id: 1006, condition: greater_than_eq(champ_value(1005), constant(1)) },
            ],
          },
          { type: :integer_number, libelle: 'citable après la répétition', stable_id: 1007 },
        ])
      end

      it 'renders the cards of its row losing « Logique conditionnelle »' do
        destroy(1003)

        expect(rendered).to eq(['enfant texte', 'enfant citable'])
      end
    end
  end

  describe 'in column mode, the conditions citing the columns of a champ' do
    def column(stable_id) = Logic::ChampColumnValue.new(stable_id, "type_de_champ/#{stable_id}")

    let_it_be(:procedure, refind: true) do
      create(:procedure, public_type_de_champs: [
        { type: :text, libelle: 'texte', stable_id: 2001 },
        { type: :header_section, level: 1, libelle: 'titre', stable_id: 2002 },
        { type: :drop_down_list, libelle: 'liste', stable_id: 2003, options: ['a', 'b'] },
        { type: :yes_no, libelle: 'intermédiaire', stable_id: 2004, condition: ds_eq(column(2003), constant('a')) },
        { type: :text, libelle: 'citant', stable_id: 2005, condition: ds_eq(column(2004), constant(true)) },
        { type: :integer_number, libelle: 'autre', stable_id: 2006 },
        { type: :text, libelle: 'fin', stable_id: 2007 },
      ])
    end

    def destroy(stable_id) = delete :destroy, params: { procedure_id: procedure.id, stable_id: }, format: :turbo_stream

    def create_at_the_top(type_champ) = post :create, params: { procedure_id: procedure.id, type_de_champ: { type_champ:, libelle: 'nouveau' } }, format: :turbo_stream

    it 'is the mode of the draft' do
      expect(procedure.draft_revision.champ_value_in_condition?).to be(false)
    end

    it 'renders a champ alone when its description changes' do
      update(2006, description: 'une description')

      expect(rendered).to eq(['autre'])
    end

    it 'renders a cited champ alone when renamed, its citers naming it in no error' do
      update(2003, libelle: 'liste renommée')

      expect(rendered).to eq(['liste renommée'])
    end

    it 'renders the cards citing a list once it gets an option, and the ones citing those' do
      update(2003, drop_down_options_from_text: "a\nb\nc")

      expect(rendered).to eq(['liste', 'intermédiaire', 'citant'])
    end

    # a linked list may not be cited by the value of a champ, its columns may
    it 'renders the cards below with nothing else to cite once a champ offers columns' do
      update(2001, type_champ: 'linked_drop_down_list')

      expect(rendered).to eq(['texte', 'titre', 'liste'])
    end

    it 'renders the cards below with nothing else to cite once a champ offering columns is created or removed at the top' do
      create_at_the_top('integer_number')
      expect(rendered).to eq(['texte', 'titre', 'liste'])

      destroy(procedure.draft_revision.reload.type_de_champs.find { it.libelle == 'nouveau' }.stable_id)
      expect(rendered).to eq(['texte', 'titre', 'liste'])
    end

    it 'renders the cards citing a removed champ, and the ones citing those' do
      destroy(2003)

      expect(rendered).to eq(['intermédiaire', 'citant'])
    end

    context 'when the routing rules cite the value of a champ' do
      before { procedure.defaut_groupe_instructeur.update!(routing_rule: ds_eq(champ_value(2003), constant('a'))) }

      it 'reads the mode the conditions of the editor are rendered in' do
        expect(Procedure.find(procedure.id).champ_value_in_condition?).to be(true)

        update(2001, type_champ: 'linked_drop_down_list')

        # nothing above the cards below may be cited by its value, nor is it
        expect(rendered).to eq(['texte'])
      end
    end
  end

  describe 'in column mode, removing the one champ offering columns the cards below may cite' do
    let_it_be(:procedure, refind: true) do
      create(:procedure, public_type_de_champs: [
        { type: :header_section, level: 1, libelle: 'titre', stable_id: 1001 },
        { type: :yes_no, libelle: 'oui non', stable_id: 1002 },
        { type: :text, libelle: 'texte', stable_id: 1003 },
        { type: :integer_number, libelle: 'citable', stable_id: 1004 },
        { type: :text, libelle: 'cite citable', stable_id: 1005, condition: greater_than_eq(Logic::ChampColumnValue.new(1004, 'type_de_champ/1004'), constant(1)) },
      ])
    end

    it 'renders the cards losing « Logique conditionnelle », down to the next one offering columns' do
      delete :destroy, params: { procedure_id: procedure.id, stable_id: 1002 }, format: :turbo_stream

      expect(rendered).to eq(['texte', 'citable'])
    end
  end

  describe 'a referentiel and the champs it prefills' do
    let_it_be(:procedure, refind: true) do
      create(:procedure, public_type_de_champs: [
        { type: :integer_number, libelle: 'cible', stable_id: 1003 },
        { type: :text, libelle: 'citant', stable_id: 1004, condition: greater_than_eq(champ_value(1003), constant(1)) },
        { type: :referentiel, libelle: 'référentiel', stable_id: 1005, referentiel: create(:api_referentiel, :exact_match), referentiel_mapping: { "$.nom" => { prefill: "1", prefill_stable_id: 1006 } } },
        { type: :text, libelle: 'prérempli', stable_id: 1006 },
      ])
    end

    it 'renders the referentiel once a champ it prefills is renamed' do
      update(1006, libelle: 'prérempli renommé')

      expect(rendered).to eq(['prérempli renommé', 'référentiel'])
    end

    it 'renders the champs it prefills once the referentiel is renamed' do
      update(1005, libelle: 'référentiel renommé')

      expect(rendered).to eq(['référentiel renommé', 'prérempli'])
    end
  end

  describe 'where the lists of targets list every champ above' do
    it 'renders every card below for the private annotations' do
      update(1013, libelle: 'annotation renommée')

      expect(rendered).to eq(['annotation renommée', 'annotation suivante'])
    end

    context 'when public champs may cite private annotations' do
      render_views

      before { Flipper.enable(:annotation_condition_champs_public, procedure) }
      # the flags are cached beyond the transaction of the example
      after { Flipper.disable(:annotation_condition_champs_public, procedure) }

      it 'renders every card below, and no template to fill in the lists of targets from' do
        update(1007, libelle: 'autre renommé')

        expect(rendered).to eq(['autre renommé', 'sous titre', 'répétition', 'fin'])
        expect(response.parsed_body).not_to include(TypesDeChampEditor::ConditionTargetsTemplateComponent::ID)
      end
    end
  end

  # every card of the side shows whether a date prefills from FranceConnect
  describe 'a date prefilled from FranceConnect' do
    let_it_be(:procedure, refind: true) do
      create(:procedure, public_type_de_champs: [
        { type: :text, libelle: 'texte', stable_id: 3001 },
        { type: :date, libelle: 'date', stable_id: 3002 },
        { type: :repetition, libelle: 'répétition', stable_id: 3003, children: [{ type: :date, libelle: 'date répétée', stable_id: 3004 }] },
        { type: :text, libelle: 'fin', stable_id: 3005 },
      ], private_type_de_champs: [{ type: :text, libelle: 'annotation', stable_id: 3006 }])
    end

    def prefill_from_france_connect = procedure.draft_revision.type_de_champ(3002).update!(birthdate: true, prefill_with_france_connect_information: true)

    it 'renders every card of the side once the prefilling is checked' do
      procedure.draft_revision.type_de_champ(3002).update!(birthdate: true)

      update(3002, prefill_with_france_connect_information: '1')

      expect(rendered).to contain_exactly('texte', 'date', 'répétition', 'fin')
    end

    it 'renders every card of the side once the prefilling is unchecked' do
      prefill_from_france_connect

      update(3002, prefill_with_france_connect_information: '0')

      expect(rendered).to contain_exactly('texte', 'date', 'répétition', 'fin')
    end

    it 'renders every card of the side once the date is removed' do
      prefill_from_france_connect

      delete :destroy, params: { procedure_id: procedure.id, stable_id: 3002 }, format: :turbo_stream

      expect(rendered).to contain_exactly('texte', 'répétition', 'fin')
    end
  end
end
