import { ApplicationController } from './application_controller';
import { hide, show, toggle } from '@utils';

declare global {
  interface Window {
    $crisp?: Array<[string, ...unknown[]]>;
  }
}

export class ContactController extends ApplicationController {
  static targets = [
    'inputRadio',
    'content',
    'submit',
    'submitStatus',
    'applicationSelect',
    'messagingUnavailable',
    'contactInformation',
    'contactInformationFallback'
  ];
  static values = { blockingType: String };

  declare readonly inputRadioTargets: HTMLInputElement[];
  declare readonly contentTargets: HTMLElement[];
  declare readonly submitTarget: HTMLInputElement;
  declare readonly submitStatusTarget: HTMLElement;
  declare readonly hasApplicationSelectTarget: boolean;
  declare readonly applicationSelectTarget: HTMLSelectElement;
  declare readonly messagingUnavailableTarget: HTMLElement;
  declare readonly contactInformationTargets: HTMLElement[];
  declare readonly contactInformationFallbackTarget: HTMLElement;
  declare readonly blockingTypeValue: string;

  connect() {
    this.inputRadioTargets.forEach((inputRadio) => {
      this.on(inputRadio, 'change', this.onChange.bind(this));
      this.on(inputRadio, 'keydown', this.onChange.bind(this));
    });

    if (this.hasApplicationSelectTarget) {
      this.on(
        this.applicationSelectTarget,
        'change',
        this.toggleSubmit.bind(this)
      );
    }

    this.toggleSubmit();
    this.openCrispOnDesktop();
  }

  private onChange(event: Event) {
    const target = event.target as HTMLInputElement;
    const content = this.getContentForTarget(target);

    this.contentTargets.forEach((content) => {
      hide(content);
      content.setAttribute('aria-hidden', 'true');
    });

    if (target.checked && content) {
      show(content);
      content.setAttribute('aria-hidden', 'false');
    }

    this.toggleSubmit();
  }

  private toggleSubmit() {
    const reviewQuestion = this.inputRadioTargets.some(
      (input) => input.checked && input.value == this.blockingTypeValue
    );
    const option = this.hasApplicationSelectTarget
      ? this.applicationSelectTarget.selectedOptions[0]
      : undefined;
    const messagingUnavailable =
      reviewQuestion && option?.dataset.messagingAvailable == 'false';
    const disabled = this.hasApplicationSelectTarget
      ? messagingUnavailable
      : reviewQuestion;

    if (this.hasApplicationSelectTarget) {
      this.applicationSelectTarget.required = reviewQuestion;
      this.toggleMessagingUnavailable(
        messagingUnavailable,
        option?.dataset.contactInformation
      );
    }

    if (this.submitTarget.disabled == disabled) return;

    this.submitTarget.disabled = disabled;
    this.submitStatusTarget.textContent = disabled
      ? (this.submitStatusTarget.dataset.message ?? '')
      : '';
  }

  private toggleMessagingUnavailable(
    unavailable: boolean,
    contactInformation?: string
  ) {
    let contactInformationFound = false;
    this.contactInformationTargets.forEach((element) => {
      const selected = element.dataset.key == contactInformation;
      contactInformationFound ||= selected;
      toggle(element, selected);
    });
    toggle(this.contactInformationFallbackTarget, !contactInformationFound);
    toggle(this.messagingUnavailableTarget, unavailable);
  }

  private getLabelForTarget(target: HTMLInputElement) {
    const labelSelector = `label[for="${target.id}"]`;
    return document.querySelector(labelSelector);
  }

  private getContentForTarget(target: HTMLInputElement) {
    const label = this.getLabelForTarget(target);
    if (!label) {
      return null;
    }
    const contentSelector = label.getAttribute('aria-controls');

    if (contentSelector) {
      return document.getElementById(contentSelector);
    }
  }

  private openCrispOnDesktop() {
    if (!window.matchMedia('(min-width: 768px)').matches) return;

    requestAnimationFrame(() => {
      window.$crisp?.push(['do', 'chat:open']);
    });
  }
}
