# frozen_string_literal: true

# The cards a stream renders again, besides the one edited
# (Administrateurs::TypesDeChampDependents).
describe Administrateurs::TypesDeChampController, type: :controller do
  include Logic

  let(:procedure) do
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

    it 'renders every card below once the conditions no longer cite a champ (column mode)' do
      [1004, 1005, 1006, 1010].each { procedure.draft_revision.type_de_champ(it).update!(condition: nil) }
      procedure.draft_revision.type_de_champ(1006).update!(condition: greater_than_eq(champ_value(1003), constant(1)))

      delete :destroy, params: { procedure_id: procedure.id, stable_id: 1006 }, format: :turbo_stream

      expect(rendered).to eq(['autre', 'sous titre', 'répétition', 'fin'])
    end
  end

  describe 'removing the one champ the cards below may cite' do
    def destroy(stable_id) = delete :destroy, params: { procedure_id: procedure.id, stable_id: }, format: :turbo_stream

    context 'at the top of the form' do
      let(:procedure) do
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
      let(:procedure) do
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

  describe 'a referentiel and the champs it prefills' do
    let(:procedure) do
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

    it 'renders every card below when public champs may cite private annotations' do
      Flipper.enable(:annotation_condition_champs_public, procedure)

      update(1007, libelle: 'autre renommé')

      expect(rendered).to eq(['autre renommé', 'sous titre', 'répétition', 'fin'])
    end
  end
end
