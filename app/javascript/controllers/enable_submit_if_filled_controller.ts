import { Controller } from '@hotwired/stimulus';

export class EnableSubmitIfFilledController extends Controller {
  static targets = ['submit', 'input', 'fileList'];

  declare readonly submitTargets: (HTMLButtonElement | HTMLInputElement)[];
  declare readonly inputTargets: (HTMLInputElement | HTMLTextAreaElement)[];
  declare readonly fileListTargets: HTMLUListElement[];

  // Several input targets when a combobox is the input: it renders its value in
  // hidden inputs, re-rendered by React, one per selected item for a multiple
  // combobox, a single one (empty when nothing is selected) otherwise.
  fill() {
    const filled =
      this.inputTargets.some((input) => input.value.trim() != '') ||
      this.fileListTargets.some((list) => list.childElementCount > 0);

    for (const submit of this.submitTargets) {
      submit.disabled = !filled;
    }
  }
}
