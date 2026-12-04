# frozen_string_literal: true

module Dsfr
  module InputErrorable
    extend ActiveSupport::Concern
    include ChampAriaLabelledbyHelper

    included do
      delegate :object, to: :@form
      delegate :errors, to: :object

      renders_one :hint

      def dsfr_group_classname
        if dsfr_champ_container == :fieldset
          'fr-fieldset'
        elsif dsfr_input_classname.present? # non fillable element
          "#{dsfr_input_classname}-group"
        end
      end

      def input_group_error_class_names
        return {} if dsfr_group_classname.nil?

        {
          "#{dsfr_group_classname}--error" => errors_on_attribute?,
          "#{dsfr_group_classname}--valid" => !errors_on_attribute? && errors_on_another_attribute? && object.try(attribute).present?,
        }
      end

      def errors_on_attribute?
        # When the object is a Champ, errors can be stored as nested errors on the dossier
        # or directly on the champ object
        if object.is_a?(ChampData)
          dossier_errors_for_champ.any? || errors.any?
        else
          errors.has_key?(attribute_or_rich_body)
        end
      end

      # errors helpers
      def error_full_messages
        # When the object is a Champ, errors can be stored as nested errors on the dossier
        # because validation adds errors to champ instances that may differ from the form object
        # or directly on the champ object
        if object.is_a?(ChampData)
          # Keep only message text (without attribute prefix) to avoid displaying
          # the same error twice with two different formats.
          (dossier_errors_for_champ + errors.map(&:message)).uniq
        else
          errors.full_messages_for(attribute_or_rich_body)
        end
      end

      def fieldset_error_opts
        if dsfr_champ_container == :fieldset && errors_on_attribute?
          labelledby = [champ_fieldset_legend_id(@champ)]
          labelledby << describedby_id if describedby_present?
          labelledby << @champ.error_id(@attribute)

          {
            aria: { labelledby: labelledby.join(' ') },
          }
        else
          {}
        end
      end

      def default_hint
        # HtmlSafeTranslation honours the `_html` convention that `I18n.t` ignores.
        # Not the view-context `t`: a slot reads this hint before any render.
        key = "activerecord.attributes.#{object.class.name.underscore}.hints.#{@attribute}"

        if I18n.exists?(key)
          ActiveSupport::HtmlSafeTranslation.translate(key, application_name: APPLICATION_NAME)
        elsif I18n.exists?("#{key}_html")
          ActiveSupport::HtmlSafeTranslation.translate("#{key}_html", application_name: APPLICATION_NAME)
        end
      end

      private

      def dossier_errors_for_champ
        object.dossier.errors
          .filter do |error|
            # Match nested errors where the champ public_id matches this champ's public_id
            error.is_a?(ActiveModel::NestedError) &&
            error.inner_error.base.respond_to?(:public_id) &&
            error.inner_error.base.public_id == object.public_id
          end.map(&:message)
      end

      # lookup for edge case from `form.rich_text_area`
      #   rich text uses _rich_#{attribute}, but it is saved on #{attribute}, as well as error messages
      def attribute_or_rich_body
        case @input_type
        when :rich_text_area
          attribute.to_s.sub(/\Arich_/, '').to_sym
        else
          attribute
        end
      end

      def fr_fieldset?
        !['fr-input', 'fr-radio', 'fr-select'].include?(dsfr_input_classname)
      end

      def input_error_class_names
        {
          "#{dsfr_input_classname}--error": errors_on_attribute?,
        }
      end

      def react_input_opts(other_opts = {})
        input_opts(other_opts, true).compact
      end

      def input_opts(other_opts = {}, react = false)
        @opts = @opts.deep_merge!(other_opts)
        @opts[react ? :class_name : :class] = class_names(map_array_to_hash_with_true(@opts[:class])
                                      .merge({
                                        'fr-password__input': password?,
                                             'fr-input': !react,
                                             'fr-mb-0': true,
                                      }.merge(input_error_class_names)))

        aria_describedby = []

        aria_describedby.concat(describedby_ids)

        if errors_on_attribute?
          # A champ owns its error id; any other object relies on the component's own one.
          if object.respond_to?(:error_id)
            aria_describedby << object.error_id(attribute)
          elsif respond_to?(:error_id)
            aria_describedby << error_id
          end
          # React props are checked against a strict schema: an unknown key breaks the mount.
          @opts.deep_merge!('aria-invalid': true) if !react
        end

        if aria_describedby.present?
          if react
            @opts.deep_merge!('aria-describedby': aria_describedby.uniq.join(' '))
          else
            # Templates often pass aria: { describedby: }: a second 'aria-describedby' key would render the attribute twice.
            @opts[:aria] = { **@opts[:aria].to_h, describedby: token_list(@opts.dig(:aria, :describedby), aria_describedby) }
          end
        end

        if @required
          @opts[react ? :is_required : :required] = true
        end

        if email?
          @opts.deep_merge!(data: {
            action: "blur->email-input#checkEmail",
            'email-input-target': 'input',
          })
        end

        @opts.deep_merge!(data: { controller: token_list(@opts.dig(:data, :controller), 'autoresize' => autoresize?) })

        @opts
      end

      def errors_on_another_attribute?
        !errors.empty?
      end

      def map_array_to_hash_with_true(array_or_string_or_nil)
        Array(array_or_string_or_nil).index_with { true }
      end

      # Replaces `hint?` because view_component considers that
      # having `default_hint` method means we always render a hint,
      # which is not true.
      def hint_renderable? = hint&.content?

      def password?
        false
      end

      def email?
        false
      end

      def autoresize?
        false
      end
    end

    # The description blocks the input refers to: a component that renders them apart overrides it.
    def describedby_ids = describedby_present? ? [describedby_id] : []
  end
end
