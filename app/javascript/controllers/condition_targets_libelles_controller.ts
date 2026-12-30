import { ApplicationController } from './application_controller';

// Sits on the template of the targets of a condition
// (TypesDeChampEditor::ConditionTargetsTemplateComponent). Once a stream
// brought a new one, copies its libelles into the lists of targets of the
// page, by value: a stream renaming a champ renders again the cards that name
// it in their errors only (Administrateurs::TypesDeChampDependents), the
// others still show its former libelle.
export class ConditionTargetsLibellesController extends ApplicationController {
  static values = { version: String };

  versionValueChanged() {
    const libelles = new Map(
      Array.from(
        this.element.querySelectorAll<HTMLOptionElement>('option[value]'),
        (option) => [option.value, option.text]
      )
    );

    document
      .querySelectorAll<HTMLOptionElement>(
        'select[data-controller~="condition-targets-template"] option[value]'
      )
      .forEach((option) => {
        const libelle = libelles.get(option.value);
        if (libelle != undefined && option.text != libelle) {
          option.text = libelle;
        }
      });
  }
}
