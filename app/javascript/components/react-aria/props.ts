import type { ReactNode } from 'react';
import * as v from 'valibot';

import type { Loader } from './hooks';

export const Item = v.strictObject({
  id: v.optional(v.string()),
  label: v.string(),
  value: v.string(),
  data: v.optional(v.any()),
  mandatory: v.optional(v.boolean()),
  icon: v.optional(v.string()),
  description: v.optional(v.string())
});
export type Item = v.InferOutput<typeof Item>;

const ArrayOfTuples = v.pipe(
  v.array(v.strictTuple([v.string(), v.union([v.string(), v.number()])])),
  v.transform((items) =>
    items.map<Item>(([label, value]) => ({ label, value: String(value) }))
  )
);

const ArrayOfStrings = v.pipe(
  v.array(v.string()),
  v.transform((items) => items.map<Item>((label) => ({ label, value: label })))
);

const ItemsSchema = v.union([v.array(Item), ArrayOfStrings, ArrayOfTuples]);

export const Section = v.strictObject({
  id: v.optional(v.string()),
  label: v.string(),
  items: ItemsSchema
});
export type Section = { id?: string; label: string; items: Item[] };

const ComboBoxPropsSchema = v.partial(
  v.strictObject({
    id: v.string(),
    inputId: v.string(),
    className: v.string(),
    name: v.string(),
    label: v.string(),
    labelId: v.string(),
    ariaLabelledbyPrefix: v.string(),
    description: v.string(),
    isRequired: v.boolean(),
    isDisabled: v.boolean(),
    'aria-label': v.string(),
    'aria-labelledby': v.string(),
    'aria-describedby': v.string(),
    items: ItemsSchema,
    formValue: v.picklist(['text', 'key']),
    form: v.string(),
    data: v.record(v.string(), v.string())
  })
);
export const MultiComboBoxProps = v.strictObject({
  ...ComboBoxPropsSchema.entries,
  ...v.partial(
    v.strictObject({
      selectedKeys: v.array(v.string()),
      allowsCustomValue: v.boolean(),
      valueSeparator: v.union([v.string(), v.literal(false)]),
      placeholder: v.string()
    })
  ).entries
});
export const RemoteComboBoxProps = v.strictObject({
  ...ComboBoxPropsSchema.entries,
  ...v.partial(
    v.strictObject({
      selectedKey: v.nullable(v.string()),
      minimumInputLength: v.number(),
      limit: v.number(),
      debounce: v.number(),
      coerce: v.picklist(['Default', 'AnnuaireEducation']),
      placeholder: v.string(),
      translations: v.record(v.string(), v.string())
    })
  ).entries,
  usePost: v.optional(v.boolean(), false)
});
export type MultiComboBoxProps = v.InferOutput<typeof MultiComboBoxProps>;
export type RemoteComboBoxProps = v.InferInput<typeof RemoteComboBoxProps> & {
  children?: ReactNode;
  loader: Loader | string;
  translation?: Record<string, string>;
  onChange?: (item: Item | null) => void;
};

const SelectProps = v.partial(
  v.strictObject({
    items: v.union([v.array(Item), ArrayOfStrings, ArrayOfTuples]),
    sections: v.array(Section),
    id: v.string(),
    triggerId: v.string(),
    className: v.string(),
    name: v.string(),
    label: v.string(),
    description: v.string(),
    isRequired: v.boolean(),
    isDisabled: v.boolean(),
    'aria-label': v.string(),
    'aria-labelledby': v.string(),
    'aria-describedby': v.string(),
    placeholder: v.string(),
    data: v.record(v.string(), v.string()),
    labelId: v.string(),
    ariaLabelledbyPrefix: v.string(),
    alwaysShowKey: v.string(),
    disabledKeys: v.array(v.string()),
    emptyHint: v.optional(v.string()),
    searchPlaceholder: v.string(),
    selectedLabels: v.strictObject({ one: v.string(), other: v.string() })
  })
);

export const SingleSelectProps = v.strictObject({
  ...SelectProps.entries,
  value: v.optional(v.nullable(v.string()), '')
});

export const MultipleSelectProps = v.strictObject({
  ...SelectProps.entries,
  value: v.optional(v.array(v.string()), [])
});
