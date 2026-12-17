import { ApplicationController } from './application_controller';

export class MenuButtonController extends ApplicationController {
  static targets = ['button', 'menu'];

  declare readonly buttonTarget: HTMLButtonElement;
  declare readonly menuTarget: HTMLElement;

  connect() {
    this.setup();
    // capture: stop the click before the item's own listeners (Stimulus actions, DSFR modals)
    this.element.addEventListener('click', this.blockDisabledMenuitem, true);
  }

  disconnect() {
    this.element.removeEventListener('click', this.blockDisabledMenuitem, true);
    super.disconnect();
  }

  // a disabled menuitem uses aria-disabled to stay focusable, so the browser does not block it
  private blockDisabledMenuitem = (event: Event) => {
    const target = event.target as HTMLElement;
    if (target.closest('[role="menuitem"][aria-disabled="true"]')) {
      event.preventDefault();
      event.stopPropagation();
    }
  };

  private get isOpen() {
    return (this.element as HTMLElement).classList.contains('open');
  }

  private get isMenu() {
    return this.menuTarget.getAttribute('role') == 'menu';
  }

  private setup() {
    // see:
    // To progressively enhance this navigation widget that is by default accessible,
    // the class to hide the menu and the inclusion of tabindex="-1" on the interactive menuitem
    // content should be added with JavaScript on load.
    this.menuTarget.classList.add('fade-in-down');
    if (this.isMenu) {
      this.menuItems.map((menuItem) => menuItem.setAttribute('tabindex', '-1'));
    }

    this.on('click', (event) => {
      const target = event.target as HTMLElement;
      if (this.buttonTarget == target || this.buttonTarget.contains(target)) {
        event.preventDefault();

        if (this.isOpen) {
          this.close();
        } else {
          this.open();
        }
      }
    });
    this.on('keydown', (event: KeyboardEvent) => {
      const target = event.target as HTMLElement;
      if (this.buttonTarget == target) {
        this.onButtonKeydown(event);
      } else if (
        this.menuTarget == target ||
        this.menuTarget.contains(target)
      ) {
        if (this.isMenu) {
          this.onMenuKeydown(event);
        } else {
          this.onRegionKeydown(event);
        }
      }
    });

    // a region keeps the natural tab order: once the focus has left it, the open panel would hide the focused element
    this.on('focusout', (event: FocusEvent) => {
      const next = event.relatedTarget;
      if (
        !this.isMenu &&
        this.isOpen &&
        next instanceof Element &&
        !this.isInside(next)
      ) {
        this.collapse();
      }
    });

    this.on(document.body, 'click', (event) => {
      const target = event.target as HTMLElement;
      if (this.isOpen && this.isClickOutside(target)) {
        this.menuTarget.classList.remove('fade-in-down');
        this.close();
      }
    });
  }

  close() {
    this.collapse();
    this.setFocusToMenuitem(null);
  }

  private collapse() {
    this.buttonTarget.setAttribute('aria-expanded', 'false');
    this.menuTarget.parentElement?.classList.remove('open');
  }

  private open(focusMenuItem: 'first' | 'last' = 'first') {
    this.buttonTarget.setAttribute('aria-expanded', 'true');
    this.menuTarget.parentElement?.classList.add('open');
    this.dispatch('open');
    // a disclosure keeps the focus on its button
    if (!this.isMenu) return;
    this.menuTarget.focus();

    requestAnimationFrame(() => {
      if (focusMenuItem == 'first') {
        this.setFocusToFirstMenuitem();
      } else {
        this.setFocusToLastMenuitem();
      }
    });
  }

  private isClickOutside(target: HTMLElement) {
    return (
      target.isConnected &&
      target != document.body &&
      !this.isInside(target) &&
      this.isOpen
    );
  }

  // a combobox renders its list in a portal, outside of the menu
  private isInside(target: Element) {
    return (
      this.element.contains(target) ||
      target.closest('reach-portal, #rac-portal') != null
    );
  }

  private get currentMenuItem() {
    return this.menuTarget.querySelector<HTMLElement>(
      '[role="menuitem"]:focus'
    );
  }

  private get menuItems() {
    return [
      ...this.menuTarget.querySelectorAll<HTMLElement>('[role="menuitem"]')
    ];
  }

  private setFocusToMenuitem(menuItem: HTMLElement | null) {
    if (menuItem) {
      menuItem.focus();
    } else {
      this.buttonTarget.focus();
    }
  }

  private setFocusToFirstMenuitem() {
    this.setFocusToMenuitem(this.menuItems[0]);
  }

  private setFocusToLastMenuitem() {
    const length = this.menuItems.length;
    this.setFocusToMenuitem(this.menuItems[length - 1]);
  }

  setFocusToPreviousMenuitem() {
    const { currentMenuItem, menuItems } = this;

    if (currentMenuItem) {
      const index = menuItems.indexOf(currentMenuItem);
      if (index == 0) {
        this.setFocusToLastMenuitem();
      } else {
        this.setFocusToMenuitem(menuItems[index - 1]);
      }
    }
  }

  setFocusToNextMenuitem() {
    const { currentMenuItem, menuItems } = this;

    if (currentMenuItem) {
      const index = menuItems.indexOf(currentMenuItem);
      if (index == menuItems.length - 1) {
        this.setFocusToFirstMenuitem();
      } else {
        this.setFocusToMenuitem(menuItems[index + 1]);
      }
    }
  }

  performMenuAction(target: EventTarget | null) {
    // a synthetic Event('click') runs listeners but neither submits a form nor follows a link
    if (target instanceof HTMLElement) target.click();
  }

  private onButtonKeydown(event: KeyboardEvent) {
    let stopPropagation = false;
    switch (event.key) {
      case ' ':
      case 'Enter':
        if (this.isOpen) {
          this.close();
        } else {
          this.open();
        }
        stopPropagation = true;
        break;
      case 'ArrowDown':
      case 'Down':
        if (this.isMenu) {
          this.open();
          stopPropagation = true;
        }
        break;
      case 'Esc':
      case 'Escape':
        this.close();
        stopPropagation = true;
        break;
      case 'Up':
      case 'ArrowUp':
        if (this.isMenu) {
          this.open('last');
          stopPropagation = true;
        }
        break;
      default:
        break;
    }

    if (stopPropagation) {
      event.stopPropagation();
      event.preventDefault();
    }
  }

  // a widget inside the region (an open listbox, a dialog) may have handled Escape already
  private onRegionKeydown(event: KeyboardEvent) {
    if (event.defaultPrevented || !this.isOpen) return;
    if (event.key == 'Escape' || event.key == 'Esc') {
      this.close();
      event.stopPropagation();
      event.preventDefault();
    }
  }

  onMenuKeydown(event: KeyboardEvent) {
    let stopPropagation = false;
    if (event.ctrlKey || event.altKey || event.metaKey) {
      return;
    }

    if (event.shiftKey) {
      if (event.key == 'Tab') {
        this.close();
        stopPropagation = true;
      }
    } else {
      switch (event.key) {
        case ' ':
          // a button activates natively on Space: clicking it here would submit twice
          if (event.target instanceof HTMLButtonElement) break;
          this.performMenuAction(event.target);
          stopPropagation = true;
          break;
        case 'Esc':
        case 'Escape':
          this.close();
          stopPropagation = true;
          break;
        case 'Up':
        case 'ArrowUp':
          this.setFocusToPreviousMenuitem();
          stopPropagation = true;
          break;
        case 'ArrowDown':
        case 'Down':
          this.setFocusToNextMenuitem();
          stopPropagation = true;
          break;
        case 'Home':
        case 'PageUp':
          this.setFocusToFirstMenuitem();
          stopPropagation = true;
          break;
        case 'End':
        case 'PageDown':
          this.setFocusToLastMenuitem();
          stopPropagation = true;
          break;
        case 'Tab':
          this.close();
          break;
        default:
          break;
      }
    }

    if (stopPropagation) {
      event.stopPropagation();
      event.preventDefault();
    }
  }
}
