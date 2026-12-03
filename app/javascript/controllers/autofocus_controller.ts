import { Controller } from '@hotwired/stimulus';

export class AutofocusController extends Controller {
  connect() {
    const element = this.element as HTMLElement;
    element.focus();
    // a button has a value too, and no text to select
    if (
      element instanceof HTMLInputElement ||
      element instanceof HTMLTextAreaElement
    ) {
      element.setSelectionRange(0, element.value.length);
    }
  }
}
