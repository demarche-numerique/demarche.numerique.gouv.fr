# frozen_string_literal: true

FactoryBot.define do
  factory :champ_suggestion, class: 'ChampSuggestions::TextSuggestion' do
    transient do
      value { 'Marlène' }
    end

    dossier
    source_dossier { association :dossier }
    procedure_id { dossier.procedure.id }
    source_procedure_id { source_dossier.procedure.id }
    stable_id { 1 }
    type_champ { 'text' }
    type { ChampSuggestion.class_for(ChampMatching::ComparableValue::COMPARISON_NAMESPACES.fetch(type_champ)).sti_name }
    position { 1 }
    score { 0.9 }
    source_payload { { 'attributes' => { 'value' => value } } }
  end
end
