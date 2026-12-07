import Component from '@glimmer/component';
import { action } from '@ember/object';
import { tracked } from '@glimmer/tracking';
import { on } from '@ember/modifier';

export default class ResourceEditor extends Component {
  @tracked isOpen = false;
  @tracked isSaving = false;
  @tracked editingId = null;
  @tracked values = {};
  @tracked error = '';
  @tracked deleteError = '';

  get fields() {
    return this.args.config.fields.map((field) => {
      const options = field.optionsKey
        ? this.args.lookups[field.optionsKey] || []
        : field.options || [];
      const value = Object.hasOwn(this.values, field.key)
        ? this.values[field.key]
        : field.default ?? '';
      const selectedUnit = field.unitField
        ? this.values[field.unitField]
        : field.unitLookup
          ? (this.args.lookups[field.unitLookup.lookupKey] || []).find(
            (option) => String(option[field.unitLookup.lookupValueKey]) ===
              String(this.values[field.unitLookup.sourceField]),
          )?.[field.unitLookup.unitKey]
          : '';
      const mappedOptions = options.map((option) => ({
        value: option[field.valueKey ?? 'value'],
        label: field.unitLabelKey
          ? `${option[field.labelKey ?? 'label']} (${option[field.unitLabelKey]})`
          : option[field.labelKey ?? 'label'],
        group: option.group,
        selected: String(option[field.valueKey ?? 'value']) === String(value),
      }));
      const groupLabels = [...new Set(mappedOptions.map((option) => option.group).filter(Boolean))];
      return {
        ...field,
        label: selectedUnit ? `${field.label} (${selectedUnit})` : field.label,
        value,
        required: !field.optional && !(field.optionalOnEdit && this.editingId),
        isCheckbox: field.type === 'checkbox',
        isSelect: field.type === 'select',
        optionGroups: groupLabels.map((label) => ({
          label,
          options: mappedOptions.filter((option) => option.group === label),
        })),
        ungroupedOptions: mappedOptions.filter((option) => !option.group),
      };
    });
  }

  get columnSpan() {
    return this.args.config.columns.length + 1;
  }

  get rows() {
    return this.args.rows.map((row) => ({
      ...row,
      cells: this.args.config.columns.map((column) => ({
        value: this.formatValue(row[column.key], column, row),
      })),
    }));
  }

  @action
  openCreate() {
    this.editingId = null;
    this.values = {};
    this.error = '';
    this.deleteError = '';
    this.isOpen = true;
  }

  @action
  edit(row) {
    this.editingId = row[this.args.config.idField];
    this.values = Object.fromEntries(this.args.config.fields.map((field) => {
      let value = row[field.key];
      if (field.type === 'datetime-local' && value) value = new Date(value).toISOString().slice(0, 16);
      if (field.type === 'date' && value) value = new Date(value).toISOString().slice(0, 10);
      return [field.key, value ?? field.default ?? ''];
    }));
    this.error = '';
    this.deleteError = '';
    this.isOpen = true;
  }

  @action
  update(field, event) {
    let value = field.type === 'checkbox' ? event.target.checked : event.target.value;
    if (field.filter === 'phone') {
      const sanitized = value.replace(/[^0-9+() -]/g, '');
      value =
        sanitized[0] === '+'
          ? `+${sanitized.slice(1).replace(/\+/g, '')}`
          : sanitized.replace(/\+/g, '');
      event.target.value = value;
    }
    this.values = { ...this.values, [field.key]: value };
  }

  @action
  async submit(event) {
    event.preventDefault();
    this.isSaving = true;
    this.error = '';
    const payload = {};
    for (const field of this.args.config.fields) {
      const raw = this.values[field.key] ?? field.default ?? '';
      if (field.optionalOnEdit && this.editingId && raw === '') continue;
      if (raw === '' && field.optional) {
        if (field.nullable) payload[field.key] = null;
        continue;
      }
      if (field.type === 'checkbox') payload[field.key] = Boolean(raw);
      else if (
        field.type === 'number' ||
        (field.type === 'select' && field.valueType !== 'string')
      ) payload[field.key] = Number(raw);
      else if (field.type === 'datetime-local') payload[field.key] = new Date(raw).toISOString();
      else if (field.type === 'date') payload[field.key] = new Date(`${raw}T00:00:00.000Z`).toISOString();
      else payload[field.key] = raw;
    }
    try {
      await this.args.onSave(this.args.config.key, this.editingId, payload);
      this.isOpen = false;
      this.editingId = null;
      this.values = {};
    } catch (error) {
      this.error = error.message;
    } finally {
      this.isSaving = false;
    }
  }

  @action
  async remove(row) {
    const id = row[this.args.config.idField];
    if (!window.confirm(`¿Eliminar el registro ${id}?`)) return;
    this.deleteError = '';
    try {
      await this.args.onDelete(this.args.config.key, id);
    } catch (error) {
      this.deleteError = error.message;
    }
  }

  @action
  cancel() {
    this.isOpen = false;
    this.editingId = null;
    this.values = {};
    this.error = '';
  }

  formatValue(value, column, row) {
    if (value === null || value === undefined || value === '') return '—';
    if (column.lookupKey) {
      const match = (this.args.lookups[column.lookupKey] || []).find(
        (row) => String(row[column.lookupValueKey]) === String(value),
      );
      const label = match?.[column.lookupLabelKey] ?? value;
      const unit = column.unitLookup
        ? match?.[column.unitLookup.unitKey]
        : column.unitKey
          ? row[column.unitKey]
          : '';
      return unit ? `${label} (${unit})` : label;
    }
    if (column.format === 'currency') {
      return new Intl.NumberFormat('es-CO', {
        style: 'currency',
        currency: 'USD',
        minimumFractionDigits: 2,
      }).format(Number(value) || 0);
    }
    if (column.format === 'principal') return value ? 'Principal' : 'Adicional';
    if (column.format === 'date') {
      const date = new Date(value);
      return Number.isNaN(date.valueOf()) ? '—' : date.toLocaleDateString('es-CO');
    }
    const unit = column.unitLookup
      ? (this.args.lookups[column.unitLookup.lookupKey] || []).find(
        (option) => String(option[column.unitLookup.lookupValueKey]) ===
          String(row[column.unitLookup.sourceField]),
      )?.[column.unitLookup.unitKey]
      : column.unitKey
        ? row[column.unitKey]
        : '';
    return unit ? `${value} ${unit}` : String(value);
  }

<template>
  <section class="admin-resource-editor">
    <div class="ember-admin-heading">
      <div><p class="admin-kicker">Administración</p><h1>{{@config.title}}</h1></div>
      <div class="admin-resource-actions"><button type="button" class="admin-primary-button" {{on "click" this.openCreate}}>Añadir</button><button type="button" class="admin-quiet-button" {{on "click" @onReload}}>Actualizar</button></div>
    </div>
    {{#if this.deleteError}}<p class="resource-error" role="alert">{{this.deleteError}}</p>{{/if}}
    {{#if this.isOpen}}
      <form class="ember-admin-form" {{on "submit" this.submit}}>
        <h2>{{if this.editingId "Editar registro" "Nuevo registro"}}</h2>
        <div class="ember-admin-fields">
          {{#each this.fields key="key" as |field|}}
            {{#if field.isCheckbox}}
              <label class="admin-checkbox"><input type="checkbox" checked={{field.value}} {{on "change" (fn this.update field)}}> {{field.label}}</label>
            {{else}}
              <label class="admin-field {{if field.isSelect 'admin-field-wide'}}">{{field.label}}
                {{#if field.isSelect}}
                  <select required={{not field.optional}} {{on "change" (fn this.update field)}}>
                    <option value="">Selecciona…</option>
                    {{#each field.optionGroups as |group|}}
                      <optgroup label={{group.label}}>
                        {{#each group.options as |choice|}}<option value={{choice.value}} selected={{choice.selected}}>{{choice.label}}</option>{{/each}}
                      </optgroup>
                    {{/each}}
                    {{#each field.ungroupedOptions as |choice|}}<option value={{choice.value}} selected={{choice.selected}}>{{choice.label}}</option>{{/each}}
                  </select>
                {{else}}
                  <input type={{field.type}} value={{field.value}} step={{field.step}} min={{field.min}} max={{field.max}} maxlength={{field.maxLength}} inputmode={{field.inputMode}} pattern={{field.pattern}} placeholder={{field.placeholder}} required={{field.required}} {{on "input" (fn this.update field)}}>
                {{/if}}
                {{#if field.helpText}}<small class="admin-field-help">{{field.helpText}}</small>{{/if}}
              </label>
            {{/if}}
          {{/each}}
        </div>
        {{#if this.error}}<p class="resource-error" role="alert">{{this.error}}</p>{{/if}}
        <div class="admin-form-actions"><button type="submit" class="admin-primary-button" disabled={{this.isSaving}}>{{if this.isSaving "Guardando…" (if this.editingId "Guardar cambios" "Crear")}}</button><button type="button" class="admin-quiet-button" {{on "click" this.cancel}}>Cancelar</button></div>
      </form>
    {{/if}}
    <div class="ember-admin-table-wrap">
      <table class="ember-admin-table">
        <thead><tr>{{#each @config.columns as |column|}}<th>{{column.label}}</th>{{/each}}<th>Acciones</th></tr></thead>
        <tbody>
          {{#each this.rows as |row|}}
            <tr>{{#each row.cells as |cell|}}<td>{{cell.value}}</td>{{/each}}<td class="admin-row-actions"><button type="button" {{on "click" (fn this.edit row)}}>Editar</button><button type="button" class="admin-row-danger" {{on "click" (fn this.remove row)}}>Eliminar</button></td></tr>
          {{else}}<tr><td class="admin-empty" colspan={{this.columnSpan}}>No hay registros para mostrar.</td></tr>{{/each}}
        </tbody>
      </table>
    </div>
  </section>
</template>
}