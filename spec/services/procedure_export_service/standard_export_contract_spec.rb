# frozen_string_literal: true

# Integrators read the standard export (no export template) by column position.
# Do not update these lists to make a change pass: new data goes into export templates.
RSpec.describe "Standard export contract" do
  let(:frozen) { "The standard export is frozen for integrators. Expose new data through export templates (Etablissement::DISPLAYABLE_COLUMNS or EXPORTABLE_ETABLISSEMENT_COLUMNS)." }

  let(:head) { ["ID", "Email", "FranceConnect ?"] }
  let(:tail) { ["À archiver", "État du dossier", "Dernière mise à jour le", "Dernière mise à jour du dossier le", "Déposé le", "Passé en instruction le", "Traité le", "Motivation de la décision", "Instructeurs"] }
  let(:etablissement) { ["Établissement SIRET", "Établissement siège social", "Établissement NAF", "Établissement libellé NAF", "Établissement Adresse", "Établissement numero voie", "Établissement type voie", "Établissement nom voie", "Établissement complément adresse", "Établissement code postal", "Établissement localité", "Établissement code INSEE localité", "Entreprise SIREN", "Entreprise capital social", "Entreprise numero TVA intracommunautaire", "Entreprise forme juridique", "Entreprise forme juridique code", "Entreprise nom commercial", "Entreprise raison sociale", "Entreprise SIRET siège social", "Entreprise code effectif entreprise", "Entreprise date de création", "Entreprise état administratif", "Entreprise nom", "Entreprise prénom", "Association RNA", "Association titre", "Association objet", "Association date de création", "Association date de déclaration", "Association date de publication"] }

  def headers(dossier, format) = dossier.public_send(:"spreadsheet_columns_#{format}", type_de_champs: []).map(&:first)

  it "freezes the Dossiers sheet of a procedure for individuals" do
    expect(headers(dossiers.en_construction, :csv)).to eq(head + ["Civilité", "Nom", "Prénom", "Dépôt pour un tiers", "Nom du mandataire", "Prénom du mandataire"] + tail), frozen
  end

  it "freezes the Dossiers sheet of a procedure for entreprises, with the etablissement inlined in CSV only" do
    expect(headers(dossiers.avec_siret, :csv)).to eq(head + etablissement + tail), frozen
    [:xlsx, :ods].each { expect(headers(dossiers.avec_siret, it)).to eq(head + ["Entreprise raison sociale"] + tail), frozen }
  end

  it "freezes the Etablissements and Avis sheets" do
    expect(Etablissement.new.spreadsheet_columns.map(&:first)).to eq(["Dossier ID", "Champ", "Établissement SIRET", "Etablissement enseigne"] + etablissement.drop(1)), frozen
    expect(Avis.new.spreadsheet_columns.map(&:first)).to eq(["Dossier ID", "Introduction", "Réponse", "Question", "Réponse oui/non", "Créé le", "Répondu le", "Instructeur", "Expert"]), frozen
  end

  it "freezes the columns of each type de champ" do
    suffixes = { "communes" => [" (Code INSEE)", " (Département)"], "departements" => [" (Code)"], "regions" => [" (Code)"], "pays" => [" (Code)"], "epci" => [" (Code)", " (Département)"], "rnf" => [" (Nom)", " (Adresse)", " (Code INSEE Ville)", " (Département)"] }

    TypeDeChamp.type_champs.each_key do |type_champ|
      columns = TypeDeChamp.new(type_champ:, libelle: "L", stable_id: 1).libelles_for_export.map(&:first)
      expect(columns).to eq(["L", *suffixes.fetch(type_champ, []).map { "L#{it}" }]), "#{type_champ}: #{frozen}"
    end
  end
end
