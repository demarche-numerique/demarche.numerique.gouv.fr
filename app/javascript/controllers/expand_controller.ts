import { ApplicationController } from './application_controller';
import { toggle, toggleExpandIcon } from '@utils';

export class ExpandController extends ApplicationController {
  static targets = ['content', 'icon'];

  declare readonly contentTarget: HTMLElement;
  declare readonly hasContentTarget: boolean;
  declare readonly iconTarget: HTMLElement;
  declare readonly hasIconTarget: boolean;

  toggle(event: Event) {
    event.preventDefault();
    toggle(this.contentTarget);
    toggleExpandIcon(this.iconTarget);

    const expanded = !this.contentTarget.classList.contains('hidden');
    const ariaTarget =
      this.element.querySelector('[aria-expanded]') ??
      (event.currentTarget as HTMLElement);
    ariaTarget.setAttribute('aria-expanded', String(expanded));
  }

  // A link to what is folded unfolds it: the browser scrolls to nothing hidden.
  // Asked for with data-action="click@document->expand#reveal".
  reveal(event: Event) {
    const hash =
      (event.target as Element).closest<HTMLAnchorElement>('a[href*="#"]')
        ?.hash ?? '';

    if (hash.length < 2 || !this.hasContentTarget) {
      return;
    }
    const content = this.contentTarget;
    const folded = content.classList.contains('hidden');

    if (folded && content.querySelector(`#${CSS.escape(hash.slice(1))}`)) {
      toggle(content, true);
      if (this.hasIconTarget) {
        toggleExpandIcon(this.iconTarget);
      }
      this.element
        .querySelector('[aria-expanded]')
        ?.setAttribute('aria-expanded', 'true');
    }
  }
}
