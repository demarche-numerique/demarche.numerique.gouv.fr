import type { ActionEvent } from '@hotwired/stimulus';

import { ApplicationController } from './application_controller';

interface HTMLTurboFrameElement extends HTMLElement {
  src: string | null;
  reload(): Promise<void>;
}

// Loads the properties of a type de champ in the drawer of the editor, when
// its card opens it: the properties show up in it once loaded, the focus on
// the libellé.
//
// The page opens it too, on ?properties=<stable id>, and on one of its parts
// with &tab=<general|options|condition>. A link of the drawer to such an
// address has the drawer show these properties in place of its own.
const PREFERENCE_KEY = 'types-de-champ-drawer-open';

export class TypeDeChampDrawerController extends ApplicationController {
  static targets = ['frame', 'libelle', 'part', 'panel', 'created', 'empty'];

  declare readonly frameTarget: HTMLTurboFrameElement;
  declare readonly panelTarget: HTMLElement;
  declare readonly emptyTarget: HTMLElement;
  declare readonly hasLibelleTarget: boolean;
  declare readonly libelleTarget: HTMLInputElement;
  declare readonly partTargets: HTMLElement[];

  // what the frame holds before it loads anything: the drawer says it loads
  #loading = '';
  #opening = false;
  // the part the drawer opens on, when it is not the first one
  #tab: string | null = null;
  #selected: string | null = null;
  #openedCreated = new Set<string>();
  #stickyObserver: ResizeObserver | null = null;
  #focusLibelle = false;

  connect() {
    this.#loading = this.frameTarget.innerHTML;
    this.on(this.frameTarget, 'turbo:frame-load', () => this.opened());
    this.on('click', (event: MouseEvent) => this.clickCard(event));
    this.on('submit', (event: SubmitEvent) =>
      (event.target as HTMLElement)
        .closest('details.type-de-champ-add')
        ?.removeAttribute('open')
    );
    this.on(this.panelTarget, 'keydown', (event: KeyboardEvent) => {
      if (event.key == 'Escape') {
        this.close();
      }
    });
    this.onGlobal('turbo:before-stream-render', () =>
      requestAnimationFrame(() => this.markSelected())
    );
    this.onGlobal('click', (event: MouseEvent) => {
      if (
        (event.target as HTMLElement).closest(
          '[data-type-de-champ-drawer-toggle]'
        )
      ) {
        this.toggle();
      }
    });
    this.followStickyHeader();
    if (readPreference()) {
      this.showPanel();
    }
    this.markSelected();
    this.openFromLocation();
  }

  disconnect() {
    this.#stickyObserver?.disconnect();
    super.disconnect();
  }

  private followStickyHeader() {
    const sticky = document.querySelector<HTMLElement>(
      '.sticky-header-container'
    );
    if (!sticky) {
      return;
    }
    const update = () =>
      (this.element as HTMLElement).style.setProperty(
        '--sticky-header-height',
        `${sticky.offsetHeight}px`
      );
    this.#stickyObserver = new ResizeObserver(update);
    this.#stickyObserver.observe(sticky);
    update();
  }

  load(event: ActionEvent) {
    const stableId = String(event.params.stableId);
    if (
      !this.panelTarget.hidden &&
      !this.frameTarget.hidden &&
      this.#selected == stableId
    ) {
      this.close();
    } else {
      this.showProperties(stableId, event.params.url, true);
    }
  }

  close() {
    const button =
      this.propertiesButton(this.#selected) ??
      document.querySelector<HTMLElement>('[data-type-de-champ-drawer-toggle]');
    this.panelTarget.hidden = true;
    savePreference(false);
    this.select(null);
    button?.focus();
  }

  private toggle() {
    if (!this.panelTarget.hidden) {
      this.close();
      return;
    }
    const url = this.propertiesButton(this.#selected)?.dataset
      .typeDeChampDrawerUrlParam;
    if (this.#selected && url) {
      this.showProperties(this.#selected, url, false);
    } else {
      this.showPanel();
    }
  }

  private showPanel() {
    this.panelTarget.hidden = false;
    savePreference(true);
    this.emptyTarget.hidden = false;
    this.frameTarget.hidden = true;
    this.markSelected();
  }

  private showProperties(stableId: string, url: string, focusLibelle: boolean) {
    this.panelTarget.hidden = false;
    savePreference(true);
    this.emptyTarget.hidden = true;
    this.frameTarget.hidden = false;
    this.#focusLibelle = focusLibelle;
    this.select(stableId);
    this.loadProperties(url);
  }

  // The focus still comes back to the card that opened the drawer.
  show(event: ActionEvent) {
    const { searchParams } = new URL(
      (event.currentTarget as HTMLAnchorElement).href
    );
    const url = this.propertiesButton(searchParams.get('properties'))?.dataset
      .typeDeChampDrawerUrlParam;

    // not a type de champ of this page: the link is followed
    const stableId = searchParams.get('properties');
    if (url && stableId) {
      event.preventDefault();
      this.#tab = searchParams.get('tab');
      this.showProperties(stableId, url, false);
    }
  }

  private clickCard(event: MouseEvent) {
    const target = event.target as HTMLElement;
    if (
      this.panelTarget.hidden ||
      target.closest('button, a, input, select, textarea, label, form')
    ) {
      return;
    }
    const button = target
      .closest('.type-de-champ-card')
      ?.querySelector<HTMLButtonElement>(
        ':scope > .type-de-champ-card__footer [data-type-de-champ-drawer-stable-id-param]'
      );
    if (!button) {
      return;
    }
    const stableId = button.dataset.typeDeChampDrawerStableIdParam;
    const url = button.dataset.typeDeChampDrawerUrlParam;
    if (!stableId || !url) {
      return;
    }
    this.showProperties(stableId, url, false);
  }

  createdTargetConnected(button: HTMLButtonElement) {
    const stableId = button.dataset.typeDeChampDrawerStableIdParam;
    const url = button.dataset.typeDeChampDrawerUrlParam;
    if (stableId && url && !this.#openedCreated.has(stableId)) {
      this.#openedCreated.add(stableId);
      this.showProperties(stableId, url, true);
    }
  }

  private select(stableId: string | null) {
    this.#selected = stableId;
    this.markSelected();
  }

  private markSelected() {
    this.element
      .querySelectorAll('.type-de-champ-item--selected')
      .forEach((item) => item.classList.remove('type-de-champ-item--selected'));
    const selected = this.propertiesButton(this.#selected);
    this.element
      .querySelectorAll('[data-type-de-champ-drawer-stable-id-param]')
      .forEach((button) =>
        button.setAttribute(
          'aria-expanded',
          String(button == selected && !this.panelTarget.hidden)
        )
      );
    selected
      ?.closest('.type-de-champ-item')
      ?.classList.add('type-de-champ-item--selected');
    this.element
      .querySelectorAll<HTMLElement>('.type-de-champ-card__footer')
      .forEach((footer) => {
        const item = footer.closest('.type-de-champ-item');
        const up = footer.querySelector<HTMLButtonElement>('.move-up');
        const down = footer.querySelector<HTMLButtonElement>('.move-down');
        if (up) {
          up.disabled = !item?.previousElementSibling?.matches(
            '.type-de-champ-item'
          );
        }
        if (down) {
          down.disabled = !item?.nextElementSibling?.matches(
            '.type-de-champ-item'
          );
        }
      });
    document
      .querySelectorAll<HTMLElement>('[data-type-de-champ-drawer-toggle]')
      .forEach((toggle) => {
        const open = !this.panelTarget.hidden;
        const label = open
          ? toggle.dataset.labelHide
          : toggle.dataset.labelShow;
        toggle.setAttribute('aria-expanded', String(open));
        if (label) {
          toggle.title = label;
          const text = toggle.querySelector('.fr-sr-only');
          if (text) {
            text.textContent = label;
          }
        }
      });
  }

  private loadProperties(url: string) {
    const frame = this.frameTarget;
    const sameUrl =
      frame.src != null && new URL(frame.src, location.href).pathname == url;

    if (this.#opening && sameUrl) {
      return;
    }
    this.#opening = true;
    // not the properties of the type de champ it showed last, while it loads
    frame.innerHTML = this.#loading;

    if (sameUrl) {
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
      requestAnimationFrame(() => {
        this.#tab = tab;
        button.focus();
        button.click();
      });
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
    const opened = !this.panelTarget.hidden;
    const part = this.partTargets.find(
      (part) => part.dataset.part == this.#tab && part.dataset.part != 'general'
    );

    if (this.#opening && opened) {
      if (part) {
        part.scrollIntoView({ block: 'start' });
        part.querySelector<HTMLElement>('h3')?.focus();
      } else if (this.#focusLibelle && this.hasLibelleTarget) {
        const libelle = this.libelleTarget;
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
    this.#focusLibelle = false;
    this.#tab = null;
  }
}

function readPreference() {
  try {
    return localStorage.getItem(PREFERENCE_KEY) == 'true';
  } catch {
    return false;
  }
}

function savePreference(open: boolean) {
  try {
    localStorage.setItem(PREFERENCE_KEY, String(open));
  } catch {
    return;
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
