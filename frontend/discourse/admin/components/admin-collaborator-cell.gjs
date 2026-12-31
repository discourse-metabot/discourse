import { LinkTo } from "@ember/routing";
import dAvatar from "discourse/ui-kit/helpers/d-avatar";

// Spike: the first cell of a list of people with a role: who it is, linked to
// what their roles give them, then the `badges` block.
const AdminCollaboratorCell = <template>
  <td class="d-table__cell --overview">
    <LinkTo
      class="d-table__overview-link admin-collaborator-cell"
      @model={{@person.user.username}}
      @route="adminCollaborator"
    >
      {{dAvatar @person.user imageSize="small"}}
      <span class="admin-collaborator-cell__names">
        <span
          class="d-table__overview-name admin-list__name"
        >{{@person.user.username}}</span>
        {{#if @person.user.name}}
          <span class="d-table__overview-about">{{@person.user.name}}</span>
        {{/if}}
      </span>
    </LinkTo>
    {{#if (has-block "badges")}}
      <div class="d-table__badges admin-list__badges">
        {{yield to="badges"}}
      </div>
    {{/if}}
  </td>
</template>;

export default AdminCollaboratorCell;
