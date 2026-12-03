import { ApplicationController } from './application_controller';

type TurboFrameElement = HTMLElement & { src: string | null };

declare const window: Window &
  typeof globalThis & {
    dsfr?: (el: HTMLElement) => { modal: { conceal: () => void } };
  };

const DATE_DEBOUNCE_DELAY = 500;

export default class FilterPreviewController extends ApplicationController {
  static values = { frame: String };

  declare readonly frameValue: string;

  preview(event: Event) {
    const target = event.target as HTMLInputElement | null;
    if (target?.type === 'date') {
      this.debounce(this.refreshFrame, DATE_DEBOUNCE_DELAY);
    } else {
      this.refreshFrame();
    }
  }

  #pendingClose?: AbortController;

  // The panel closes once the list frame has rendered the results, so it stays
  // open on a failed request. The render replaces the button that opened the
  // panel: the focus goes to its new copy, or to the heading if it is gone.
  closeOnLoad(event: Event) {
    if (event instanceof MouseEvent && isModifiedClick(event)) return;

    const modal = this.element.closest<HTMLElement>('dialog');
    const listFrame = document.getElementById(
      (this.element as HTMLFormElement).dataset.turboFrame ?? ''
    );
    if (!modal || !listFrame) return;

    this.#pendingClose?.abort();
    const pendingClose = new AbortController();
    this.#pendingClose = pendingClose;
    const { signal } = pendingClose;
    const cancel = () => pendingClose.abort();

    listFrame.addEventListener(
      'turbo:frame-load',
      () => {
        cancel();
        window.dsfr?.(modal).modal.conceal();
        focusOpener(listFrame, modal.id);
      },
      { signal }
    );
    listFrame.addEventListener('turbo:fetch-request-error', cancel, { signal });
    listFrame.addEventListener('turbo:frame-missing', cancel, { signal });
    this.element.addEventListener(
      'turbo:submit-end',
      (event) => {
        if (!(event as CustomEvent<{ success: boolean }>).detail.success) {
          cancel();
        }
      },
      { signal }
    );
  }

  private refreshFrame = () => {
    const frame = document.getElementById(
      this.frameValue
    ) as TurboFrameElement | null;
    if (!frame) return;

    const form = this.element as HTMLFormElement;
    const formData = new FormData(form);
    const params = new URLSearchParams();
    for (const [key, value] of formData.entries()) {
      if (typeof value === 'string' && value.length > 0) {
        params.append(key, value);
      }
    }

    const url = new URL(form.action, window.location.origin);
    url.search = params.toString();
    url.searchParams.set('filter_panel', '1');
    frame.src = url.toString();
  };
}

function isModifiedClick(event: MouseEvent) {
  return (
    event.button !== 0 ||
    event.metaKey ||
    event.ctrlKey ||
    event.shiftKey ||
    event.altKey
  );
}

function focusOpener(listFrame: HTMLElement, modalId: string) {
  const opener = listFrame.querySelector<HTMLElement>(
    `[aria-controls="${modalId}"]`
  );
  if (opener) {
    opener.focus();
    return;
  }

  const heading = listFrame.querySelector<HTMLElement>('h1');
  if (heading) {
    heading.tabIndex = -1;
    heading.focus();
  }
}
