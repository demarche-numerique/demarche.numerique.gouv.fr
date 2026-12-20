# frozen_string_literal: true

module Administrateurs
  class ConditionsController < AdministrateurController
    include Logic

    before_action :retrieve_procedure, :retrieve_type_de_champ_and_sources

    def update
      condition = condition_form.to_condition
      @tdc.update!(condition: condition)

      @procedure.reload
      @condition_component = build_condition_component
      @children_condition_components = build_children_condition_components
    end

    def add_row
      condition = Logic.add_empty_condition_to(@tdc.condition)
      @tdc.update!(condition: condition)

      @procedure.reload
      @condition_component = build_condition_component
      @children_condition_components = build_children_condition_components
    end

    def delete_row
      condition = condition_form.delete_row(row_index).to_condition
      @tdc.update!(condition: condition)

      @procedure.reload
      @condition_component = build_condition_component
      @children_condition_components = build_children_condition_components
    end

    def destroy
      @tdc.update!(condition: nil)

      @procedure.reload
      @condition_component = build_condition_component
      @children_condition_components = build_children_condition_components
    end

    def change_targeted_champ
      condition = condition_form.change_champ(row_index).to_condition
      @tdc.update!(condition: condition)

      @procedure.reload
      @condition_component = build_condition_component
      @children_condition_components = build_children_condition_components
    end

    private

    def build_condition_component
      Conditions::ChampsConditionsComponent.new(
        tdc: @tdc,
        upper_tdcs: @upper_tdcs,
        procedure: @procedure,
        block: @tdc.enclosing_repetition
      )
    end

    # A block's condition decides whether the conditions of its children can
    # hold (Logic::Solver): their errors are shown again.
    def build_children_condition_components
      return {} if !@tdc.repetition?

      @tdc.flat_children.filter(&:condition?).index_with do |child|
        Conditions::ChampsConditionsComponent.new(tdc: child, upper_tdcs: child.condition_source_type_de_champs, procedure: @procedure, block: @tdc)
      end
    end

    def condition_form
      ConditionForm.new(condition_params.merge({ source_tdcs: @upper_tdcs }))
    end

    def retrieve_type_de_champ_and_sources
      @tdc = draft_revision.find_and_ensure_exclusive_use(params[:stable_id])
      @upper_tdcs = @tdc.condition_source_type_de_champs
    end

    def draft_revision
      @procedure.draft_revision
    end

    def condition_params
      params
        .require(:type_de_champ)
        .require(:condition_form)
        .permit(:top_operator_name, rows: [:targeted_champ, :operator_name, :value])
    end

    def row_index
      params[:row_index].to_i
    end
  end
end
