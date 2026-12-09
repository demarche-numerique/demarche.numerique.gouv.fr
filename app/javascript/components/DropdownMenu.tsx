import {
  Autocomplete,
  Collection,
  Header,
  Menu,
  MenuItem,
  MenuSection,
  Popover,
  useFilter
} from 'react-aria-components';
import { useEffect, useMemo, useRef, useState, type Key } from 'react';
import * as v from 'valibot';

import './react-aria/components/Popover.css';
import { SearchField } from './react-aria/components/SearchField';
import { DropdownItemContent } from './react-aria/components/ListBox';
import { Section } from './react-aria/props';

const Props = v.strictObject({
  // what its buttons name: `data-dropdown-menu`
  id: v.string(),
  sections: v.array(Section),
  // the field of the form of a button taking the item picked
  name: v.string(),
  searchLabel: v.string(),
  searchPlaceholder: v.string(),
  emptyLabel: v.string()
});
type Props = v.InferInput<typeof Props>;

// the keys a button lists in a data attribute, separated by spaces
function keys(list: string | undefined) {
  return list?.split(' ').filter(Boolean) ?? [];
}

// A menu with a search, for any number of buttons rendered by the server: it
// opens under the button pressed, and submits the form of that button with
// the item picked. A button names its menu (`data-dropdown-menu`), and may
// leave items out (`data-dropdown-menu-hidden`) or disable some
// (`data-dropdown-menu-disabled`).
export default function DropdownMenu(maybeProps: Props) {
  const { id, sections, name, searchLabel, searchPlaceholder, emptyLabel } =
    useMemo(() => v.parse(Props, maybeProps), [maybeProps]);
  const [trigger, setTrigger] = useState<HTMLButtonElement | null>(null);
  const triggerRef = useMemo(() => ({ current: trigger }), [trigger]);
  const popoverRef = useRef<HTMLElement>(null);
  // the side of the button the menu opened on: it stays there as the search
  // shortens it, not over to the other side
  const [side, setSide] = useState<'top' | 'bottom' | null>(null);
  const { contains } = useFilter({ sensitivity: 'base' });

  useEffect(() => {
    // a press, or an arrow as on any menu button
    const open = (event: Event) => {
      const button =
        event.target instanceof Element
          ? event.target.closest<HTMLButtonElement>(
              'button[data-dropdown-menu]'
            )
          : null;
      if (button?.dataset.dropdownMenu != id) return;

      const pressed =
        event instanceof KeyboardEvent
          ? event.key == 'ArrowDown' || event.key == 'ArrowUp'
          : true;

      if (pressed) {
        event.preventDefault();
        setSide(null);
        setTrigger(button);
      }
    };

    document.addEventListener('click', open);
    document.addEventListener('keydown', open);
    return () => {
      document.removeEventListener('click', open);
      document.removeEventListener('keydown', open);
    };
  }, [id]);

  useEffect(() => {
    trigger?.setAttribute('aria-expanded', 'true');
    return () => trigger?.setAttribute('aria-expanded', 'false');
  }, [trigger]);

  const listed = useMemo(() => {
    const hidden = keys(trigger?.dataset.dropdownMenuHidden);

    return sections
      .map((section) => ({
        ...section,
        items: section.items.filter((item) => !hidden.includes(item.value))
      }))
      .filter((section) => section.items.length > 0);
  }, [sections, trigger]);

  // the popover and its menu are named as the button
  const label = trigger?.textContent?.trim();

  const close = () => {
    // back to the button, unless the focus already went elsewhere
    if (popoverRef.current?.contains(document.activeElement)) {
      trigger?.focus();
    }
    setTrigger(null);
  };

  const add = (typeChamp: Key) => {
    const form = trigger?.form;
    const field = form?.elements.namedItem(name);

    if (form && field instanceof HTMLInputElement) {
      field.value = String(typeChamp);
      form.requestSubmit();
    }
    setTrigger(null);
  };

  return (
    <>
      {/* the buttons answer from here on */}
      <span hidden data-dropdown-menu-ready={id} />
      <Popover
        ref={popoverRef}
        triggerRef={triggerRef}
        isOpen={trigger != null}
        onOpenChange={(isOpen) => {
          if (!isOpen) close();
        }}
        aria-label={label}
        placement={`${side ?? 'bottom'} start`}
        shouldFlip={side == null}
        className="react-aria-Popover select-popover dropdown-menu-popover"
        // the search next to the button: under the types when the menu opens
        // above it, where it stays as the search shortens the menu
        style={({ placement }) => ({
          display: 'flex',
          flexDirection: placement == 'top' ? 'column-reverse' : 'column',
          width: '24rem'
        })}
      >
        <Autocomplete
          filter={contains}
          onInputChange={() =>
            setSide(
              (side) =>
                side ??
                (popoverRef.current?.dataset.placement == 'top'
                  ? 'top'
                  : 'bottom')
            )
          }
        >
          <SearchField
            autoFocus
            aria-label={searchLabel}
            placeholder={searchPlaceholder}
            style={{ margin: 4 }}
          />
          <Menu
            aria-label={label}
            className="dropdown-listbox"
            items={listed}
            disabledKeys={keys(trigger?.dataset.dropdownMenuDisabled)}
            onAction={add}
            renderEmptyState={() => emptyLabel}
          >
            {(section) => (
              // a numeric key cannot collide with the value of an item
              <MenuSection id={listed.indexOf(section)}>
                <Header className="dropdown-section-header">
                  {section.label}
                </Header>
                <Collection items={section.items}>
                  {(item) => (
                    <MenuItem
                      id={item.value}
                      textValue={item.label}
                      className="dropdown-item"
                    >
                      <DropdownItemContent
                        icon={item.icon}
                        label={item.label}
                      />
                    </MenuItem>
                  )}
                </Collection>
              </MenuSection>
            )}
          </Menu>
        </Autocomplete>
      </Popover>
    </>
  );
}
