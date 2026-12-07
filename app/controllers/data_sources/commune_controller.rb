# frozen_string_literal: true

class DataSources::CommuneController < DataSources::BaseController
  def search
    if params[:q].present? && params[:q].length > 1
      response = APIGeoService.commune_by_name_or_postal_code(params[:q])
      results = JSON.parse(response.body, symbolize_names: true)

      render json: APIGeoService.format_commune_response(results, params[:with_combined_code])
    else
      render json: []
    end

  rescue JSON::ParserError
    Sentry.capture_message("Commune API failure", extra: { code: response.code, body: response.body.to_s.truncate(200) })
    return head :bad_gateway
  end
end
