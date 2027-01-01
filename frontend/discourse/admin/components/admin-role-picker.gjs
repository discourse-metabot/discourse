import Component from "@glimmer/component";
import { action } from "@ember/object";
import { service } from "@ember/service";
import DMultiSelect from "discourse/ui-kit/d-multi-select";
import dIcon from "discourse/ui-kit/helpers/d-icon";
import DSelect from "discourse/ui-kit/select/d-select";

const ICONS = { group: "users", bot: "robot" };
const iconOf = ({ kind }) => ICONS[kind];

// Spike: picks several records, `{ id, name, kind }`, from what `@load` finds
// for a term. `@value` and `@onChange` hold the records, for their names.
export default class AdminRolePicker extends Component {
  @service siteSettings;

  get ids() {
    return this.args.value.map(({ id }) => id);
  }

  @action
  async loadOptions(term) {
    return { options: await this.args.load(term) };
  }

  @action
  change(_ids, records) {
    this.args.onChange(records);
  }

  <template>
    {{! TODO (select-kit-replacement-cleanup): Remove the legacy branch after rollout. }}
    {{#if this.siteSettings.enable_new_select_controls}}
      <DSelect
        ...attributes
        @load={{this.loadOptions}}
        @multiple={{true}}
        @onChange={{this.change}}
        @texts={{hash ariaLabel=@label placeholder=@label}}
        @value={{this.ids}}
        @valueRecords={{@value}}
      />
    {{else}}
      <DMultiSelect
        ...attributes
        @label={{@label}}
        @loadFn={{@load}}
        @onChange={{@onChange}}
        @selection={{@value}}
      >
        <:selection as |item|>{{item.name}}</:selection>
        <:result as |item|>
          {{#let (iconOf item) as |icon|}}
            {{#if icon}}{{dIcon icon}}{{/if}}
          {{/let}}
          {{item.name}}
        </:result>
      </DMultiSelect>
    {{/if}}
  </template>
}
