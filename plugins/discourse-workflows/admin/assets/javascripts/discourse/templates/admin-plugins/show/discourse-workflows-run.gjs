import DelegatedRuns from "discourse/plugins/discourse-workflows/admin/components/workflows/delegated-runs";

export default <template>
  <div class="admin-config-page__main-area">
    <DelegatedRuns @workflows={{@controller.model.workflows}} />
  </div>
</template>
