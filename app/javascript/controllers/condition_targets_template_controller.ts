import { ApplicationController } from './application_controller';

const TEMPLATE_ID = 'condition-targets-template';
// The version of the template a list was filled in from. The server renders
// none: a stream bringing the list back to its chosen target drops it.
const FILLED_ATTRIBUTE = 'data-condition-targets-filled';

// Fills in the list of targets of a condition row, which the server renders
// with its chosen target only, from the champs of the form the editor renders
// once (TypesDeChampEditor::ConditionTargetsTemplateComponent): the same
// options Conditions::ConditionsComponent#target_options_html renders. It does
// so as the list gets used, and again once a stream changed the template, as
// it would otherwise offer champs renamed or removed since.
export class ConditionTargetsTemplateController extends ApplicationController {
  static values = { stableId: String };
  declare readonly stableIdValue: string;

  connect() {
    // mousedown opens the list: it has to be filled in by then
    for (const eventName of ['focus', 'mousedown', 'keydown']) {
      this.on(eventName, () => this.fill());
    }
  }

  private fill() {
    const select = this.element as HTMLSelectElement;
    const template = document.getElementById(TEMPLATE_ID);
    if (!template) return;

    // the value of its condition-targets-libelles controller
    const version = template.dataset.conditionTargetsLibellesVersionValue ?? '';
    if (select.getAttribute(FILLED_ATTRIBUTE) == version) return;

    const current = select.value;
    const entries = Array.from(template.querySelectorAll('option'));
    select.replaceChildren(
      select.options[0],
      ...targetOptions(entries, this.stableIdValue)
    );
    select.value = current;
    if (select.selectedIndex < 0) select.selectedIndex = 0;
    select.setAttribute(FILLED_ATTRIBUTE, version);
  }
}

// What TypeDeChamp#upper_type_de_champs lists: the champs before it on its
// level, then, in a repetition, the ones before the repetition.
function upperEntries(
  entries: HTMLOptionElement[],
  stableId: string
): HTMLOptionElement[] {
  const index = entries.findIndex(
    (entry) => entry.dataset.stableId == stableId
  );
  if (index < 0) return [];

  const repetition = entries[index].dataset.repetition;
  const siblings = entries
    .slice(0, index)
    .filter((entry) => entry.dataset.repetition == repetition);
  if (repetition == undefined) return siblings;

  return siblings.concat(upperEntries(entries, repetition));
}

// Grouped as Conditions::ConditionsComponent#sources_by_section groups them:
// under the header section at the top of the tree that precedes them, a group
// with no target left out.
function targetOptions(entries: HTMLOptionElement[], stableId: string) {
  const groups = new Map<
    string,
    { section?: HTMLOptionElement; targets: HTMLOptionElement[] }
  >();
  let section: HTMLOptionElement | undefined;

  for (const entry of upperEntries(entries, stableId)) {
    if (entry.dataset.section != undefined) {
      section = entry;
      continue;
    }
    const key = section?.dataset.stableId ?? '';
    const group = groups.get(key) ?? { section, targets: [] };
    groups.set(key, group);
    if (entry.hasAttribute('value')) group.targets.push(entry);
  }

  return [...groups.values()]
    .filter(({ targets }) => targets.length > 0)
    .flatMap(({ section, targets }) => [
      ...(section ? [sectionOption(section)] : []),
      ...targets.map(targetOption)
    ]);
}

function sectionOption(section: HTMLOptionElement) {
  const option = document.createElement('option');
  option.text = section.text;
  option.disabled = true;
  return option;
}

function targetOption(target: HTMLOptionElement) {
  const option = document.createElement('option');
  option.text = target.text;
  option.value = target.value;
  return option;
}
