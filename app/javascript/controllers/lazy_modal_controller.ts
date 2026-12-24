import { ApplicationController } from './application_controller';

interface HTMLTurboFrameElement extends HTMLElement {
  src: string | null;
}

declare const window: Window &
  typeof globalThis & { dsfr?: (el: HTMLElement) => { modal: unknown } };

export default class LazyModalController extends ApplicationController {
  static targets = ['frame', 'loading'];

  declare readonly frameTarget: HTMLTurboFrameElement;
  declare readonly hasLoadingTarget: boolean;
  declare readonly loadingTarget: HTMLTemplateElement;

  load(event: Event): void {
    const button = event.currentTarget as HTMLButtonElement;
    const frame = this.frameTarget;

    const src = button.getAttribute('src');
    if (src) {
      if (this.hasLoadingTarget) {
        frame.replaceChildren(this.loadingTarget.content.cloneNode(true));
      }

      // Une session expirée n'arrive jamais jusqu'ici : la page de connexion
      // porte turbo-visit-control, et Turbo quitte le frame pour elle. Reste le
      // cas d'une réponse qui ne contient pas le frame attendu — on recharge la
      // page courante plutôt que d'afficher un fragment orphelin.
      frame.addEventListener(
        'turbo:frame-missing',
        (event) => {
          event.preventDefault();
          window.location.reload();
        },
        { once: true }
      );

      // DSFR opens the modal on click, before its content has loaded. If the
      // user closes it in the meantime, it must stay closed once loaded.
      const modalId = button.getAttribute('aria-controls');
      const watchConceal = new AbortController();
      let concealed = false;
      document.addEventListener(
        'dsfr.conceal',
        (event) => {
          if ((event.target as Element).id === modalId) concealed = true;
        },
        { signal: watchConceal.signal }
      );

      frame.src = src;

      frame.addEventListener(
        'turbo:frame-load',
        () => {
          watchConceal.abort();
          if (concealed) return;

          if (modalId) {
            const modal = document.getElementById(modalId);
            if (modal && window.dsfr) {
              // Temporarily remove aria-controls from all OTHER trigger buttons
              // This prevents DSFR from finding the first button instead of the clicked one
              // and giving the focus to the first matching button
              const allButtons = document.querySelectorAll(
                `[aria-controls="${modalId}"]`
              );
              const otherButtonsAriaControls: Array<{
                button: Element;
                value: string;
              }> = [];

              allButtons.forEach((btn) => {
                if (
                  btn !== button &&
                  btn !== modal.querySelector('.fr-btn--close')
                ) {
                  const value = btn.getAttribute('aria-controls');
                  if (value) {
                    otherButtonsAriaControls.push({ button: btn, value });
                    btn.removeAttribute('aria-controls');
                  }
                }
              });

              // @ts-expect-error type not enforced
              window.dsfr(modal).modal.disclose();

              // Restore aria-controls on other buttons after modal is opened
              requestAnimationFrame(() => {
                otherButtonsAriaControls.forEach(({ button, value }) => {
                  button.setAttribute('aria-controls', value);
                });
              });
            }
          }
        },
        { once: true }
      );
    }
  }
}
