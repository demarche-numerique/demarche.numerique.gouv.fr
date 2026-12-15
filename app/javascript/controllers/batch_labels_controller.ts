import { ApplicationController } from './application_controller';
import { enable } from '@utils';

export class BatchLabelsController extends ApplicationController {
  static targets = [
    'loadForm',
    'content',
    'loading',
    'checkbox',
    'submit',
    'loaded'
  ];

  declare readonly loadFormTarget: HTMLFormElement;
  declare readonly contentTarget: HTMLElement;
  declare readonly loadingTarget: HTMLTemplateElement;
  declare readonly submitTarget: HTMLButtonElement;

  load() {
    this.contentTarget.setAttribute('aria-busy', 'true');
    this.contentTarget.replaceChildren(
      this.loadingTarget.content.cloneNode(true)
    );
    this.loadFormTarget.requestSubmit();
  }

  loadedTargetConnected() {
    this.contentTarget.removeAttribute('aria-busy');
  }

  loadEnded(event: CustomEvent<{ success: boolean }>) {
    if (!event.detail.success) {
      this.contentTarget.removeAttribute('aria-busy');
    }
  }

  checkboxTargetConnected(checkbox: HTMLInputElement) {
    if (checkbox.dataset.mixed == 'true') {
      checkbox.indeterminate = true;
    }
  }

  touch(event: Event) {
    const checkbox = event.currentTarget as HTMLInputElement;
    enable(this.submitTarget);
    const state = checkbox
      .closest('.fr-checkbox-group')
      ?.querySelector<HTMLInputElement>('[data-batch-labels-state]');
    if (state) {
      state.value = checkbox.checked ? '1' : '0';
      state.disabled =
        checkbox.dataset.mixed != 'true' &&
        checkbox.checked === checkbox.defaultChecked;
    }
  }
}
