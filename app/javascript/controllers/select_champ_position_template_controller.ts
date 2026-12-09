import { ApplicationController } from './application_controller';

export class SelectChampPositionTemplateController extends ApplicationController {
  static targets = ['select', 'template'];
  static values = {
    templateId: String
  };
  // this element is updated via turbostream as the source of truth for all select
  declare readonly templateIdValue: string;
  declare readonly selectTargets: HTMLSelectElement[];

  #observer?: MutationObserver;
  #refresh?: number;

  // The places change with every edit of the block, rendered again or not:
  // a select with nowhere to go hides.
  connect() {
    this.#observer = new MutationObserver(() => this.scheduleRefresh());
    this.#observer.observe(this.element, {
      childList: true,
      subtree: true,
      attributes: true,
      attributeFilter: ['data-kind', 'data-height', 'data-current']
    });
    this.scheduleRefresh();
  }

  disconnect() {
    this.#observer?.disconnect();
    if (this.#refresh) {
      cancelAnimationFrame(this.#refresh);
    }
  }

  selectTargetConnected(selectElement: HTMLSelectElement) {
    selectElement.addEventListener('focus', this);
    selectElement.addEventListener('change', this);
  }

  selectTargetDisconnected(selectElement: HTMLSelectElement) {
    selectElement.removeEventListener('focus', this);
    selectElement.removeEventListener('change', this);
  }

  handleEvent(event: Event) {
    switch (event.type) {
      case 'focus':
        this.onFocus(event);
        break;
      case 'change':
        this.onChange(event);
        break;
    }
  }

  private onFocus(event: Event): void {
    const focusedSelect = event.target as HTMLSelectElement;
    const options = this.places(focusedSelect);
    const { selected } = focusedSelect.dataset;
    const atRest = Array.from(focusedSelect.options).find(
      (option) => option.value == selected
    );

    if (options) {
      focusedSelect.innerHTML = options
        .map((option) => {
          const place = option.cloneNode(true) as HTMLOptionElement;
          if (place.value == selected) {
            // where it sits: the line of the select at rest, under its label
            place.textContent = atRest?.textContent ?? place.textContent;
            place.setAttribute('selected', 'selected');
            place.setAttribute('disabled', 'disabled');
          }
          return place.outerHTML;
        })
        .join('');
    }
  }

  // The places of the block the type de champ may take, and its own line: not
  // within itself, after one of its kind only (a header section after a header
  // section), and where the header sections it brings along still fit.
  private places(select: HTMLSelectElement): HTMLOptionElement[] | undefined {
    const { selected, stableId, kind, height, current } = select.dataset;
    const template = this.element.querySelector<HTMLElement>(
      `#${this.templateIdValue}`
    );

    if (template) {
      return Array.from(template.querySelectorAll('option')).filter(
        (option) => {
          const { within = '', kind: placeKind, room } = option.dataset;

          return (
            option.value == selected ||
            (option.value != current &&
              !(stableId && within.split(' ').includes(stableId)) &&
              (placeKind == 'first' || placeKind == kind) &&
              Number(room) >= Number(height))
          );
        }
      );
    }
  }

  private scheduleRefresh(): void {
    this.#refresh ??= requestAnimationFrame(() => {
      this.#refresh = undefined;
      for (const select of this.selectTargets) {
        const places = this.places(select);
        if (places && select.form) {
          select.form.hidden = places.length < 2;
        }
      }
    });
  }

  private onChange(event: Event): void {
    const changedSelectTarget = event.target as HTMLSelectElement;
    if (changedSelectTarget.value != changedSelectTarget.dataset.selected) {
      changedSelectTarget.form?.requestSubmit();
    }
    event.stopImmediatePropagation();
  }
}
