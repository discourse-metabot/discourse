import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { service } from "@ember/service";
import AdminList from "discourse/admin/components/admin-list";
import { ajax } from "discourse/lib/ajax";
import { popupAjaxError } from "discourse/lib/ajax-error";
import DButton from "discourse/ui-kit/d-button";
import DPageSubheader from "discourse/ui-kit/d-page-subheader";
import dAgeWithTooltip from "discourse/ui-kit/helpers/d-age-with-tooltip";
import { i18n } from "discourse-i18n";

// Spike: the workflows someone's role lets them run.
export default class DelegatedRuns extends Component {
  @service toasts;

  @tracked running = null;
  @tracked startedAt = {};

  @action
  lastRun(workflow) {
    return this.startedAt[workflow.id] ?? workflow.last_run_at;
  }

  @action
  async run(workflow) {
    this.running = workflow.id;
    try {
      await ajax(`/admin/plugins/discourse-workflows/run/${workflow.id}.json`, {
        type: "POST",
      });
      this.startedAt = { ...this.startedAt, [workflow.id]: new Date() };
      this.toasts.success({
        duration: "short",
        data: {
          message: i18n("discourse_workflows.delegated_runs.started", {
            name: workflow.name,
          }),
        },
      });
    } catch (error) {
      popupAjaxError(error);
    } finally {
      this.running = null;
    }
  }

  <template>
    <DPageSubheader
      @titleLabel={{i18n "discourse_workflows.delegated_runs.title"}}
    />
    {{#if @workflows.length}}
      <AdminList class="workflows-delegated-runs" @items={{@workflows}}>
        <:head as |Header|>
          <Header>{{i18n
              "discourse_workflows.delegated_runs.workflow"
            }}</Header>
          <Header>{{i18n
              "discourse_workflows.delegated_runs.last_run"
            }}</Header>
          <Header />
        </:head>
        <:row as |workflow cell|>
          <td class="d-table__cell --overview">
            <div class="d-table__overview-name">{{workflow.name}}</div>
          </td>
          <cell.Detail
            @label={{i18n "discourse_workflows.delegated_runs.last_run"}}
          >
            {{#let (this.lastRun workflow) as |lastRun|}}
              {{#if lastRun}}
                {{dAgeWithTooltip lastRun format="medium"}}
              {{else}}
                {{i18n "discourse_workflows.delegated_runs.never"}}
              {{/if}}
            {{/let}}
          </cell.Detail>
          <cell.Controls>
            <DButton
              class="btn-default btn-small"
              @action={{fn this.run workflow}}
              @icon="play"
              @isLoading={{eq this.running workflow.id}}
              @label="discourse_workflows.delegated_runs.run"
            />
          </cell.Controls>
        </:row>
      </AdminList>
    {{else}}
      <p>{{i18n "discourse_workflows.delegated_runs.empty"}}</p>
    {{/if}}
  </template>
}
