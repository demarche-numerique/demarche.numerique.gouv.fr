import { ApplicationController } from './application_controller';

// Numbers the cards of the types de champ editor after the order the page
// shows them in, at the root and in each repeatable block, whenever a card is
// inserted, removed or moved: a stream renders the card it edits, not the
// ones that follow it.
export class TypesDeChampPositionsController extends ApplicationController {
  static targets = ['card'];

  #scheduled = false;

  cardTargetConnected() {
    this.schedule();
  }

  cardTargetDisconnected() {
    this.schedule();
  }

  // once per frame, however many cards a stream moves
  private schedule() {
    if (this.#scheduled) return;
    this.#scheduled = true;
    requestAnimationFrame(() => {
      this.#scheduled = false;
      this.renumber();
    });
  }

  private renumber() {
    this.element
      .querySelectorAll('ul.types-de-champ-block')
      .forEach((block) => {
        block
          .querySelectorAll(':scope > li.type-de-champ')
          .forEach((card, index) => {
            const position = card.querySelector(
              ':scope > .type-de-champ-container > .footer > .position'
            );
            const text = String(index + 1);
            if (position && position.textContent?.trim() != text) {
              position.textContent = text;
            }
          });
      });
  }
}
