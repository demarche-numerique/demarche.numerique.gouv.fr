import { ApplicationController } from './application_controller';

// Numbers the cards of the types de champ editor after the order the page
// shows them in, at the root and in each repeatable block, and marks the first
// and the last of each (they hide the move up and down buttons), whenever a
// card is inserted, removed or moved: a stream renders the card it edits, not
// its neighbours.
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
        const cards = block.querySelectorAll(':scope > li.type-de-champ');
        cards.forEach((card, index) => {
          card.classList.toggle('first', index == 0);
          card.classList.toggle('last', index == cards.length - 1);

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
