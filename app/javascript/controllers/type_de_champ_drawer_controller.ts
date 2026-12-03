import type { ActionEvent } from '@hotwired/stimulus';

import { ApplicationController } from './application_controller';

interface HTMLTurboFrameElement extends HTMLElement {
  src: string | null;
  reload(): Promise<void>;
}

// Loads the properties of a type de champ in the drawer of the editor, when
// its card opens it. DSFR opens the drawer itself (aria-controls on the
// button): the properties show up in it once loaded, the focus on the libellé.
export class TypeDeChampDrawerController extends ApplicationController {
  static targets = ['frame', 'libelle'];

  declare readonly frameTarget: HTMLTurboFrameElement;
  declare readonly hasLibelleTarget: boolean;
  declare readonly libelleTarget: HTMLInputElement;

  // what the frame holds before it loads anything: the drawer says it loads
  #loading = '';
  #opening = false;

  connect() {
    this.#loading = this.frameTarget.innerHTML;
    this.on(this.frameTarget, 'turbo:frame-load', () => this.focusLibelle());
  }

  load(event: ActionEvent) {
    const { url } = event.params;
    const frame = this.frameTarget;

    this.#opening = true;
    // not the properties of the type de champ it showed last, while it loads
    frame.innerHTML = this.#loading;

    if (frame.src && new URL(frame.src, location.href).pathname == url) {
      void frame.reload();
    } else {
      frame.src = url;
    }
  }

  // As the drawer opens only: its properties are rendered again as they are
  // saved. The caret goes after the libellé, which a selection would have the
  // next key replace, and save.
  private focusLibelle() {
    const opened = this.frameTarget.closest('dialog')?.open;

    if (this.#opening && opened && this.hasLibelleTarget) {
      focusWhenVisible(this.libelleTarget);
    }
    this.#opening = false;
  }
}

// DSFR shows the panel of a tab a frame or so after it is rendered: a hidden
// input does not take the focus.
function focusWhenVisible(input: HTMLInputElement, tries = 10) {
  if (getComputedStyle(input).visibility == 'visible') {
    input.focus();
    input.setSelectionRange(input.value.length, input.value.length);
  } else if (tries > 0) {
    requestAnimationFrame(() => focusWhenVisible(input, tries - 1));
  }
}
