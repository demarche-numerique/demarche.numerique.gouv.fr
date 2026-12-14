# frozen_string_literal: true

describe Referentiel do
  describe 'validation' do
    describe "referentiel" do
      it 'validates type as csv/url or nil' do
        expect(build(:referentiel, type: 'Referentiels::APIReferentiel').tap(&:validate).errors.map(&:attribute)).not_to include(:type)
        expect(build(:referentiel, type: 'Referentiels::CsvReferentiel').tap(&:validate).errors.map(&:attribute)).not_to include(:type)
      end

      describe 'APIReferentiel' do
        let(:allowed_domains) { ENV.fetch('ALLOWED_API_DOMAINS_FROM_FRONTEND', '').split(',') }

        it 'validates presentater as exact_match/autocomplete or nil' do
          expect(build(:api_referentiel, mode: 'exact_match').tap(&:validate).errors.map(&:attribute)).not_to include(:mode)
          expect(build(:api_referentiel, mode: 'autocomplete').tap(&:validate).errors.map(&:attribute)).not_to include(:mode)
          expect(build(:api_referentiel, mode: nil).tap(&:validate).errors.map(&:attribute)).to include(:mode)
        end

        describe 'configured?' do
          context 'with tiptap url' do
            let(:url_tiptap_with_mentions) do
              {
                "type" => "doc",
                "content" => [
                  {
                    "type" => "paragraph",
                                    "content" => [
                                      { "type" => "text", "text" => "https://api.gouv.fr/" },
                                      { "type" => "mention", "attrs" => { "id" => "{query}", "label" => "Query" } },
                                      { "type" => "mention", "attrs" => { "id" => "tdc42", "label" => "Champ" } },
                                    ],
                  },
                ],
              }
            end

            let(:url_tiptap_static) do
              {
                "type" => "doc",
                "content" => [
                  {
                    "type" => "paragraph",
                                    "content" => [
                                      { "type" => "text", "text" => "https://api.gouv.fr/static" },
                                    ],
                  },
                ],
              }
            end

            it 'is configured with all test_data filled' do
              referentiel = build(:api_referentiel, mode: 'exact_match',
                url_tiptap: url_tiptap_with_mentions,
                test_data_tiptap: { "{query}" => "val1", "tdc42" => "val2" })
              expect(referentiel.configured?).to be true
            end

            it 'is not configured when a test_data value is missing' do
              referentiel = build(:api_referentiel, mode: 'exact_match',
                url_tiptap: url_tiptap_with_mentions,
                test_data_tiptap: { "{query}" => "val1" })
              expect(referentiel.configured?).to be false
            end

            it 'is not configured when test_data_tiptap is nil with mentions' do
              referentiel = build(:api_referentiel, mode: 'exact_match',
                url_tiptap: url_tiptap_with_mentions,
                test_data_tiptap: nil)
              expect(referentiel.configured?).to be false
            end

            it 'is configured with static URL (no mentions, no test_data needed)' do
              referentiel = build(:api_referentiel, mode: 'exact_match',
                url_tiptap: url_tiptap_static,
                test_data_tiptap: nil)
              expect(referentiel.configured?).to be true
            end

            it 'is not configured without mode' do
              referentiel = build(:api_referentiel, mode: nil,
                url_tiptap: url_tiptap_static)
              expect(referentiel.configured?).to be false
            end

            it 'is not configured without url_tiptap' do
              referentiel = build(:api_referentiel, mode: 'exact_match',
                url_tiptap: nil)
              expect(referentiel.configured?).to be false
            end
          end
        end
      end
    end
  end

  describe 'csv' do
    let(:referentiel) { create(:csv_referentiel, :with_items) }
    let(:item_ids) { referentiel.items.ids.map(&:to_s) }

    context 'with items' do
      it '#headers_with_path' do
        expect(referentiel.headers_with_path).to eq([["option", "option"], ["calorie (kcal)", "calorie_kcal"], ["poids (g)", "poids_g"]])
      end

      it '#options_for_select' do
        expect(referentiel.options_for_select).to eq([["fromage", item_ids.first], ["dessert", item_ids.second], ["fruit", item_ids.third]])
      end

      it '#drop_down_options' do
        expect(referentiel.drop_down_options).to eq(["fromage", "dessert", "fruit"])
      end

      it '#options_for_path' do
        expect(referentiel.options_for_path('calorie_kcal')).to eq([["100", "100"], ["145", "145"], ["170", "170"]])
      end

      describe '#resolve_item_id' do
        it 'resolves an item id verbatim' do
          expect(referentiel.resolve_item_id(item_ids.first)).to eq(item_ids.first)
        end

        it 'resolves a first-column label to its item id' do
          expect(referentiel.resolve_item_id("fromage")).to eq(item_ids.first)
          expect(referentiel.resolve_item_id("fruit")).to eq(item_ids.third)
        end

        it 'returns nil for an unknown value' do
          expect(referentiel.resolve_item_id("unknown")).to be_nil
        end

        it 'returns nil for a blank value' do
          expect(referentiel.resolve_item_id("")).to be_nil
          expect(referentiel.resolve_item_id(nil)).to be_nil
        end
      end
    end

    context 'with missing option' do
      before do
        item = referentiel.items.first
        data = item.data
        data['row']['option'] = nil
        item.update(data:)
      end

      it '#headers_with_path' do
        expect(referentiel.headers_with_path).to match_array([["option", "option"], ["calorie (kcal)", "calorie_kcal"], ["poids (g)", "poids_g"]])
      end

      it '#options_for_select' do
        expect(referentiel.options_for_select).to match_array([["dessert", item_ids.second], ["fruit", item_ids.third]])
      end

      it '#drop_down_options' do
        expect(referentiel.drop_down_options).to match_array(["dessert", "fruit"])
      end

      it '#options_for_path' do
        expect(referentiel.options_for_path('calorie_kcal')).to match_array([["100", "100"], ["170", "170"]])
      end
    end

    context 'with missing column' do
      before do
        item = referentiel.items.first
        data = item.data
        data['row']['calorie_kcal'] = nil
        item.update(data:)
      end

      it '#headers_with_path' do
        expect(referentiel.headers_with_path).to match_array([["option", "option"], ["calorie (kcal)", "calorie_kcal"], ["poids (g)", "poids_g"]])
      end

      it '#options_for_select' do
        expect(referentiel.options_for_select).to match_array([["fromage", item_ids.first], ["dessert", item_ids.second], ["fruit", item_ids.third]])
      end

      it '#drop_down_options' do
        expect(referentiel.drop_down_options).to match_array(["fromage", "dessert", "fruit"])
      end

      it '#options_for_path' do
        expect(referentiel.options_for_path('calorie_kcal')).to match_array([["100", "100"], ["170", "170"]])
      end
    end
  end

  describe '.normalize_input' do
    it 'removes the spaces of a number typed in groups of digits' do
      expect(Referentiel.normalize_input(' 10 003 394 896 ')).to eq('10003394896')
    end

    it 'removes the non-breaking spaces of a pasted number' do
      expect(Referentiel.normalize_input("10\u00A0003\u202F394 896")).to eq('10003394896')
    end

    it 'keeps the spaces of a text search' do
      expect(Referentiel.normalize_input(' CH DE FLEYRIAT ')).to eq('CH DE FLEYRIAT')
    end
  end
end
