import type { ActionEvent } from '@hotwired/stimulus';

import { ApplicationController } from './application_controller';

interface HTMLTurboFrameElement extends HTMLElement {
  src: string | null;
  reload(): Promise<void>;
}

// Loads the properties of a type de champ in the drawer of the editor, when
// its card opens it. DSFR opens the drawer itself (aria-controls on the
// button): the properties show up in it once loaded, the focus on the libellé.
//
// The page opens it too, on ?properties=<stable id>, and on one of its tabs
// with &tab=<general|options|condition>. A link of the drawer to such an
// address has the drawer show these properties in place of its own.
export class TypeDeChampDrawerController extends ApplicationController {
  static targets = ['frame', 'libelle', 'tab'];

  declare readonly frameTarget: HTMLTurboFrameElement;
  declare readonly hasLibelleTarget: boolean;
  declare readonly libelleTarget: HTMLInputElement;
  declare readonly tabTargets: HTMLButtonElement[];

  // what the frame holds before it loads anything: the drawer says it loads
  #loading = '';
  #opening = false;
  // the tab the drawer opens on, when it is not the first one
  #tab: string | null = null;

  connect() {
    this.#loading = this.frameTarget.innerHTML;
    this.on(this.frameTarget, 'turbo:frame-load', () => this.opened());
    this.openFromLocation();
  }

  load(event: ActionEvent) {
    this.loadProperties(event.params.url);
  }

  // The focus still comes back to the card that opened the drawer.
  show(event: ActionEvent) {
    const { searchParams } = new URL(
      (event.currentTarget as HTMLAnchorElement).href
    );
    const url = this.propertiesButton(searchParams.get('properties'))?.dataset
      .typeDeChampDrawerUrlParam;

    // not a type de champ of this page: the link is followed
    if (url) {
      event.preventDefault();
      this.#tab = searchParams.get('tab');
      this.loadProperties(url);
    }
  }

  private loadProperties(url: string) {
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

  // The parameters leave the address once read: loaded again, the page would
  // open a drawer that has been closed since.
  private openFromLocation() {
    const url = new URL(location.href);
    const stableId = url.searchParams.get('properties');
    const tab = url.searchParams.get('tab');

    if (!stableId) {
      return;
    }
    url.searchParams.delete('properties');
    url.searchParams.delete('tab');
    history.replaceState(history.state, '', url);

    const button = this.propertiesButton(stableId);
    if (button) {
      button.closest('.type-de-champ-item')?.scrollIntoView();
      // as its card would open it: the focus comes back to it as it closes
      // DSFR takes a moment to bind what is rendered: a click before does nothing
      when(
        () => button.dataset.frJsModalButton == 'true',
        () => {
          this.#tab = tab;
          button.focus();
          button.click();
        }
      );
    }
  }

  // the button of the card of a type de champ that opens its properties
  private propertiesButton(stableId: string | null) {
    return stableId
      ? this.element.querySelector<HTMLButtonElement>(
          `button[data-type-de-champ-drawer-stable-id-param="${CSS.escape(stableId)}"]`
        )
      : null;
  }

  // As the drawer opens only: its properties are rendered again as they are
  // saved. The caret goes after the libellé, which a selection would have the
  // next key replace, and save.
  private opened() {
    const opened = this.frameTarget.closest('dialog')?.open;
    const tab = this.tabTargets.find((tab) => tab.dataset.tab == this.#tab);
    const panel = document.getElementById(
      tab?.getAttribute('aria-controls') ?? ''
    );

    if (this.#opening && opened) {
      if (tab && panel && tab.getAttribute('aria-selected') != 'true') {
        // DSFR selects the first tab a moment after the tabs are rendered,
        // whatever was clicked before. It is done once the panels of the other
        // tabs are set aside: this is the panel of one of them.
        when(
          () => /fr-tabs__panel--direction-(start|end)/.test(panel.className),
          () => {
            tab.click();
            tab.focus();
          }
        );
      } else if (this.hasLibelleTarget) {
        const libelle = this.libelleTarget;
        // DSFR shows the panel of a tab a frame or so after it is rendered:
        // before, a hidden input does not take the focus
        when(
          () => getComputedStyle(libelle).visibility == 'visible',
          () => {
            libelle.focus();
            libelle.setSelectionRange(
              libelle.value.length,
              libelle.value.length
            );
          },
          10
        );
      }
    }
    this.#opening = false;
    this.#tab = null;
  }
}

// Calls back once DSFR got there, looked for at every frame: it is given a
// few seconds unless told otherwise, and nothing happens past them.
function when(ready: () => boolean, fn: () => void, tries = 300) {
  if (ready()) {
    fn();
  } else if (tries > 0) {
    requestAnimationFrame(() => when(ready, fn, tries - 1));
  }
}
