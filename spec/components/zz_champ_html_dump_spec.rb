# frozen_string_literal: true

# Temporary: dumps the editable markup of every type de champ to ENV['DUMP_DIR'].
describe EditableChamp::EditableChampComponent, type: :component do
  variants = {
    "text" => { type: :text },
    "textarea" => { type: :textarea, character_limit: "400" },
    "email" => { type: :email },
    "phone" => { type: :phone },
    "iban" => { type: :iban },
    "date_past" => { type: :date, date_in_past: "1" },
    "date_range" => { type: :date, range_date: "1", start_date: "2026-01-01", end_date: "2026-12-31" },
    "datetime" => { type: :datetime },
    "integer_number" => { type: :integer_number, range_number: "1", min_number: "1", max_number: "10" },
    "decimal_number" => { type: :decimal_number, positive_number: "1" },
    "formatted_simple" => { type: :formatted, formatted_mode: "simple", numbers_accepted: "1", letters_accepted: "1", min_character_length: "2", max_character_length: "8" },
    "formatted_advanced" => { type: :formatted, formatted_mode: "advanced", expression_reguliere: "\\d+", expression_reguliere_indications: "Des chiffres uniquement" },
    "dossier_link" => { type: :dossier_link },
    "siret" => { type: :siret },
    "rna" => { type: :rna },
    "rnf" => { type: :rnf },
    "communes" => { type: :communes },
    "departements" => { type: :departements },
    "regions" => { type: :regions },
    "pays" => { type: :pays },
    "epci" => { type: :epci },
    "address" => { type: :address },
    "civilite" => { type: :civilite },
    "checkbox" => { type: :checkbox },
    "yes_no" => { type: :yes_no },
    "drop_down_list_radios" => { type: :drop_down_list, drop_down_options: ["A", "B", "C"] },
    "drop_down_list_select" => { type: :drop_down_list, drop_down_options: (1..30).map(&:to_s) },
    "multiple_drop_down_list_checkboxes" => { type: :multiple_drop_down_list, drop_down_options: ["A", "B", "C"] },
    "multiple_drop_down_list_combobox" => { type: :multiple_drop_down_list, drop_down_options: (1..30).map(&:to_s) },
    "linked_drop_down_list" => { type: :linked_drop_down_list },
    "carte" => { type: :carte },
    "annuaire_education" => { type: :annuaire_education },
    "piece_justificative" => { type: :piece_justificative },
    "engagement_juridique" => { type: :engagement_juridique },
    "referentiel" => { type: :referentiel },
  }

  it "dumps" do
    dir = ENV.fetch('DUMP_DIR')
    variants.each do |name, attrs|
      [["avec_description", "Description de l'admin."], ["sans_description", nil]].each do |suffix, description|
        html = begin
          procedure = create(:procedure, public_type_de_champs: [attrs.merge(libelle: "Libellé du champ", description:)])
          dossier = create(:dossier, procedure:)
          champ = dossier.champ_data.first
          vc_test_request.env['warden'] = double(authenticate: nil, user: nil, authenticate?: false)
          view = vc_test_controller.view_context
          out = nil
          view.form_for(champ, url: '/') do |form|
            out = view.render(described_class.new(form:, champ:))
            ''
          end
          out.gsub(champ.stable_id.to_s, "STABLE").gsub(dossier.id.to_s, "DOSSIER")
        rescue StandardError => e
          "ERROR #{e.class}: #{e.message.lines.first}"
        end
        File.write(File.join(dir, "#{name}--#{suffix}.html"), html)
      end
    end
  end
end
