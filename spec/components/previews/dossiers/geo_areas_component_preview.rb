# frozen_string_literal: true

class Dossiers::GeoAreasComponentPreview < ViewComponent::Preview
  # Around the Champ-de-Mars, by geo area id.
  GEOMETRIES = {
    1 => { type: 'Polygon', coordinates: [[[2.2945, 48.8584], [2.2965, 48.8584], [2.2965, 48.8596], [2.2945, 48.8596], [2.2945, 48.8584]]] },
    2 => { type: 'LineString', coordinates: [[2.2900, 48.8560], [2.3000, 48.8600]] },
    3 => { type: 'Point', coordinates: [2.2980, 48.8570] },
    4 => { type: 'Polygon', coordinates: [[[2.2910, 48.8550], [2.2925, 48.8550], [2.2925, 48.8558], [2.2910, 48.8558], [2.2910, 48.8550]]] },
    5 => { type: 'Polygon', coordinates: [[[2.2990, 48.8590], [2.3010, 48.8590], [2.3010, 48.8605], [2.2990, 48.8605], [2.2990, 48.8590]]] },
  }.freeze

  # The read-only list lives in the map reader: render it as the champ does.
  MockChamp = Struct.new(:selections_utilisateur, :cadastres, :rpgs) do
    def geometry? = true

    def optional_layers = []

    def to_feature_collection
      {
        type: 'FeatureCollection',
        bbox: [2.2900, 48.8550, 2.3010, 48.8605],
        features: (selections_utilisateur + cadastres + rpgs).map do |geo_area|
          {
            type: 'Feature',
            geometry: GEOMETRIES.fetch(geo_area.id),
            properties: { id: geo_area.uuid, source: 'selection_utilisateur', description: geo_area.description }.compact,
          }
        end,
      }
    end
  end

  def default
    champ = mock_champ(
      selections: [
        mock_geo_area(1, "Polygone — 42 m²", "Zone nord"),
        mock_geo_area(2, "Ligne — 120 m", nil),
        mock_geo_area(3, "Point (46°32′18″N 2°25′42″E)", "Entrée principale"),
      ],
      cadastres: [
        mock_geo_area(4, "Parcelle n° 42 - Feuille 000 A11 - 123 m² — Commune 75127", nil),
      ],
      rpgs: [
        mock_geo_area(5, "Parcelle agricole n° 12345 - 10 ha", nil),
      ]
    )

    render_with_template(template: 'shared/champs/carte/_show', locals: { champ: })
  end

  def editing
    champ = mock_champ(
      selections: [
        mock_geo_area(1, "Polygone — 42 m²", "Zone nord"),
        mock_geo_area(2, "Ligne — 120 m", nil),
      ],
      cadastres: [],
      rpgs: []
    )

    render Dossiers::GeoAreasComponent.new(champ:, editing: true)
  end

  private

  def mock_champ(selections:, cadastres:, rpgs:)
    MockChamp.new(selections, cadastres, rpgs)
  end

  def mock_geo_area(id, label, description)
    Struct.new(:id, :uuid, :label, :description).new(id, SecureRandom.uuid, label, description)
  end
end
