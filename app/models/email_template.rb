# frozen_string_literal: true

class EmailTemplate < ApplicationRecord
  include TagsSubstitutionConcern

  belongs_to :procedure, optional: false

  module Actions
    SHOW         = :show
    ASK_QUESTION = :ask_question
    REPLY        = :reply
  end

  # Besides the state the email is sent in, which goes first in the picker.
  PREVIEW_DOSSIER_STATES = [Dossier.states.fetch(:en_construction), Dossier.states.fetch(:en_instruction)].freeze

  validates :json_body, tags: true, if: -> { json_body.present? }
  validates :json_subject, tags: true, if: -> { json_subject.present? }
  validates :body, tags: true, if: -> { json_body.blank? }
  validates :subject, tags: true, if: -> { json_subject.blank? }
  validate :json_subject_has_content, if: -> { json_subject.present? }

  def subject_for_dossier(dossier)
    rendered = if json_subject.present?
      render_tiptap_text(json_subject, dossier)
    else
      replace_tags(subject, dossier, escape: false)
    end

    (rendered.presence || replace_tags(self.class::DEFAULT_SUBJECT, dossier, escape: false)).squish
  end

  def body_for_dossier(dossier)
    if json_body.present?
      render_tiptap_html(json_body, dossier)
    else
      replace_tags(body, dossier)
    end
  end

  def actions_for_dossier(dossier)
    [EmailTemplate::Actions::SHOW, EmailTemplate::Actions::ASK_QUESTION]
  end

  def attachment_for_dossier(dossier)
    nil
  end

  def preview_dossiers
    state = self.class::DOSSIER_STATE
    procedure.preview_dossiers(states: [*(PREVIEW_DOSSIER_STATES - [state]), state])
  end

  def mentions_attestation?
    TiptapService.used_tags_and_libelle_for(tiptap_body_doc.deep_symbolize_keys).any? { it.first == DOSSIER_ATTESTATION_URL_TAG_ID }
  end

  def tiptap_body
    json_body&.to_json
  end

  def tiptap_body=(json)
    self.json_body = JSON.parse(json)
  end

  def tiptap_subject
    json_subject&.to_json
  end

  def tiptap_subject=(json)
    self.json_subject = JSON.parse(json)
  end

  # The current tiptap document as a Hash: the stored one, or the legacy
  # body/subject converted on the fly (for templates not yet migrated).
  def tiptap_body_doc
    json_body.presence || legacy_html_to_tiptap(body)
  end

  def tiptap_body_or_default
    tiptap_body_doc.to_json
  end

  def tiptap_subject_doc
    json_subject.presence || {
      "type" => "doc",
      "content" => [{ "type" => "paragraph", "content" => tiptap_inline_nodes_for(subject.presence || self.class::DEFAULT_SUBJECT) }],
    }
  end

  def tiptap_subject_or_default
    tiptap_subject_doc.to_json
  end

  def self.default_for_procedure(procedure)
    body = ActionController::Base.render(template: const_get(:DEFAULT_TEMPLATE_NAME), locals: default_template_locals(procedure)).gsub(/<!--.*?-->/m, '')
    body = body.gsub(/(?<!^|[.-])(?<!<\/strong>)\n/, ' ')
    new(subject: const_get(:DEFAULT_SUBJECT), body:, procedure:)
  end

  def self.default_template_locals(_procedure)
    { with_attestation: false }
  end

  def tiptap_inline_nodes_for(text)
    return [] if text.nil?

    parse_tags(text).filter_map do |token|
      case token
      in { tag:, id: }
        { "type" => "mention", "attrs" => { "id" => id, "label" => tag } }
      in { tag: }
        { "type" => "text", "text" => "--#{tag}--" }
      in { text: }
        { "type" => "text", "text" => text } unless text.empty?
      else
        nil
      end
    end
  end

  def dossier_tags
    super + TagsSubstitutionConcern::DOSSIER_TAGS_FOR_MAIL + TagsSubstitutionConcern::SERVICE_CONTACT_TAGS
  end

  private

  # Without substitutions a tag renders as its label, so only a subject with
  # neither text nor tag comes out blank.
  def json_subject_has_content
    node = json_subject.deep_symbolize_keys
    return if node[:content].present? && TiptapService.new.to_texts_and_tags(node).present?

    errors.add(:json_subject, :blank)
  end

  def legacy_html_to_tiptap(html)
    memoize_tags_by_libelle do
      TrixToTiptapService.new(inline_resolver: method(:tiptap_inline_nodes_for)).to_document(html)
    end
  end

  def render_tiptap_html(json, dossier)
    node = json.deep_symbolize_keys
    TiptapService.new.to_html(node, tiptap_substitutions(node, dossier, escape: true))
  end

  def render_tiptap_text(json, dossier)
    node = json.deep_symbolize_keys
    TiptapService.new.to_texts_and_tags(node, tiptap_substitutions(node, dossier, escape: false), strip: false)
  end

  # `memoize:` shares the tag values between the subject and the body of one email.
  def tiptap_substitutions(node, dossier, escape:)
    used = TiptapService.used_tags_and_libelle_for(node)
    tags_substitutions(used, dossier, escape:, memoize: true)
  end
end
