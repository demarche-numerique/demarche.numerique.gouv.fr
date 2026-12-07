import { ApplicationController } from './application_controller';

// Words the Turbo confirmation of a submit button after the option picked in the
// form: `messages` maps each option value to its confirmation message.
export class TurboConfirmChoiceController extends ApplicationController {
  static targets = ['submit', 'input'];
  static values = { messages: Object };

  declare readonly submitTarget: HTMLElement;
  declare readonly inputTarget: HTMLInputElement;
  declare readonly messagesValue: Record<string, string>;

  update() {
    const message = this.messagesValue[this.inputTarget.value];

    if (message) {
      this.submitTarget.dataset.turboConfirm = message;
    }
  }
}
