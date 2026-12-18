# frozen_string_literal: true

# The drawer of the editor: a side panel that loads the properties of a type
# de champ (PropertiesComponent) when its card asks for them. One for the page.
# It stays in the page from a type de champ to the next, so the autosave it
# carries is never cut short by the drawer closing.
class TypesDeChampEditor::DrawerComponent < ApplicationComponent
  ID = TypesDeChampEditor::CardComponent::DRAWER_ID
  FRAME_ID = 'type-de-champ-properties'
  NOTICE_ID = 'type-de-champ-drawer-notice'

  def self.title_id = Dsfr::SidePanelComponent.title_id(ID)

  private

  def title_id = self.class.title_id
end
