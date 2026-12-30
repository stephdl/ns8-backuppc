<!--
  Copyright (C) 2023 Nethesis S.r.l.
  SPDX-License-Identifier: GPL-3.0-or-later
-->
<template>
  <cv-grid fullWidth>
    <cv-row>
      <cv-column class="page-title">
        <h2>{{ $t("status.title") }}</h2>
      </cv-column>
    </cv-row>
    <cv-row v-if="error.getStatus">
      <cv-column>
        <NsInlineNotification
          kind="error"
          :title="$t('action.get-status')"
          :description="error.getStatus"
          :showCloseButton="false"
        />
      </cv-column>
    </cv-row>
    <cv-row v-if="error.getHealth">
      <cv-column>
        <NsInlineNotification
          kind="error"
          :title="$t('action.get-health')"
          :description="error.getHealth"
          :showCloseButton="false"
        />
      </cv-column>
    </cv-row>
    <cv-row v-if="error.listBackupRepositories">
      <cv-column>
        <NsInlineNotification
          kind="error"
          :title="$t('action.list-backup-repositories')"
          :description="error.listBackupRepositories"
          :showCloseButton="false"
        />
      </cv-column>
    </cv-row>
    <cv-row v-if="error.listBackups">
      <cv-column>
        <NsInlineNotification
          kind="error"
          :title="$t('action.list-backups')"
          :description="error.listBackups"
          :showCloseButton="false"
        />
      </cv-column>
    </cv-row>
    <cv-row v-if="isDiskAlmostFull">
      <cv-column>
        <NsInlineNotification
          kind="warning"
          :title="$t('status.disk_almost_full_title')"
          :description="
            $t('status.disk_almost_full_description', {
              percent: health.disk.percent,
            })
          "
          :showCloseButton="false"
        />
      </cv-column>
    </cv-row>
    <cv-row>
      <cv-column>
        <div
          class="card-grid grid-cols-1 md:grid-cols-2 xl:grid-cols-3 3xl:grid-cols-4"
        >
          <NsInfoCard
            light
            :title="$t('status.backuppc_webapp')"
            :description="this.host ? this.host : $t('status.not_configured')"
            :icon="Wikis32"
            :loading="loading.getConfiguration"
            :isErrorShown="!!error.getConfiguration"
            :errorTitle="$t('error.cannot_retrieve_configuration')"
            :errorDescription="error.getConfiguration"
            class="min-height-card"
          >
            <template slot="content">
              <NsButton
                v-if="this.host"
                kind="ghost"
                :icon="Launch20"
                :disabled="loading.getConfiguration"
                @click="goToWebapp"
              >
                {{ $t("status.open_webapp") }}
              </NsButton>
              <NsButton
                v-else
                kind="ghost"
                :disabled="loading.getConfiguration"
                :icon="ArrowRight20"
                @click="goToAppPage(instanceName, 'settings')"
              >
                {{ $t("status.configure") }}
              </NsButton>
            </template>
          </NsInfoCard>
          <NsInfoCard
            light
            :title="status.instance || '-'"
            :description="$t('status.app_instance')"
            :icon="Application32"
            :loading="loading.getStatus || loading.getConfiguration"
            class="min-height-card"
          >
            <template slot="content">
              <NsButton
                kind="ghost"
                :icon="Restart20"
                :disabled="loading.getStatus || !status.node"
                @click="isShownRestartModuleModal = true"
              >
                {{ $t("status.restart_application") }}
              </NsButton>
            </template>
          </NsInfoCard>
          <NsInfoCard
            light
            :title="installationNodeTitle"
            :titleTooltip="installationNodeTitleTooltip"
            :description="$t('status.installation_node')"
            :icon="Chip32"
            :loading="loading.getStatus || loading.getConfiguration"
            class="min-height-card"
          >
            <template slot="content">
              <NsButton
                kind="ghost"
                :icon="ArrowRight20"
                :disabled="loading.getStatus || !status.node"
                @click="goToNodeDetails"
              >
                {{ $t("status.go_to_node_details") }}
              </NsButton>
            </template>
          </NsInfoCard>
          <NsInfoCard
            light
            :title="diskTitle"
            :description="$t('status.disk')"
            :icon="DataBase32"
            :loading="loading.getHealth"
            class="min-height-card"
          >
            <!-- NsInfoCard checks the slot once, so the wrapper must exist from the first render -->
            <template slot="content">
              <div class="card-rows">
                <template v-if="health.disk">
                  <div class="card-row">
                    <NsProgressBar
                      :value="health.disk.percent"
                      :warningThreshold="70"
                      :dangerThreshold="90"
                      useStatusColors
                      height="10px"
                      class="disk-bar"
                    />
                  </div>
                  <div class="card-row">
                    {{
                      $t("status.disk_detail", {
                        used: byteFormat(health.disk.used),
                        free: byteFormat(health.disk.free),
                      })
                    }}
                  </div>
                  <div class="card-row muted break-word">
                    {{
                      health.disk.mount
                        ? $t("status.disk_mount", { mount: health.disk.mount })
                        : $t("status.disk_default_storage")
                    }}
                  </div>
                </template>
              </div>
            </template>
          </NsInfoCard>
          <NsBackupCard
            :title="core.$t('backup.title')"
            :noBackupMessage="core.$t('backup.no_backup_configured')"
            :goToBackupLabel="core.$t('backup.go_to_backup')"
            :repositoryLabel="core.$t('backup.repository')"
            :statusLabel="core.$t('common.status')"
            :statusSuccessLabel="core.$t('common.success')"
            :statusNotRunLabel="core.$t('backup.backup_has_not_run_yet')"
            :statusErrorLabel="core.$t('error.error')"
            :completedLabel="core.$t('backup.completed')"
            :durationLabel="core.$t('backup.duration')"
            :totalSizeLabel="core.$t('backup.total_size')"
            :totalFileCountLabel="core.$t('backup.total_file_count')"
            :backupDisabledLabel="core.$t('common.disabled')"
            :showMoreLabel="core.$t('common.show_more')"
            :multipleUncertainStatusLabel="
              core.$t('backup.some_backups_failed_or_are_pending')
            "
            :moduleId="instanceName"
            :moduleUiName="instanceLabel"
            :repositories="backupRepositories"
            :backups="backups"
            :loading="loading.listBackupRepositories || loading.listBackups"
            :coreContext="core"
            light
            class="min-height-card"
          />
          <NsSystemLogsCard
            :title="core.$t('system_logs.card_title')"
            :description="
              core.$t('system_logs.card_description', {
                name: instanceLabel || instanceName,
              })
            "
            :buttonLabel="core.$t('system_logs.card_button_label')"
            :router="core.$router"
            context="module"
            :moduleId="instanceName"
            light
            class="min-height-card"
          />
        </div>
      </cv-column>
    </cv-row>
    <!-- services -->
    <cv-row>
      <cv-column class="page-subtitle">
        <h4>{{ $tc("status.services", 2) }}</h4>
      </cv-column>
    </cv-row>
    <cv-row
      v-if="
        !loading.getStatus && !loading.getConfiguration && !loading.getHealth
      "
    >
      <cv-column v-if="error.getStatus || !status.services.length">
        <cv-tile light>
          <NsEmptyState :title="$t('status.no_services')"> </NsEmptyState>
        </cv-tile>
      </cv-column>
      <cv-column v-else-if="servicesList.length">
        <div
          class="card-grid grid-cols-1 md:grid-cols-2 xl:grid-cols-3 3xl:grid-cols-4"
        >
          <NsSystemdServiceCard
            v-for="service in servicesList"
            :key="service.name"
            light
            class="min-height-card"
            :serviceName="service.name"
            :active="service.active"
            :failed="service.failed"
            :enabled="service.enabled"
            :icon="Cube32"
            :failedLabel="$t('status.service_failed')"
            :activeLabel="core.$t('common.active')"
            :inactiveLabel="core.$t('common.not_active')"
            :enabledLabel="core.$t('common.enabled')"
            :disaledLabel="core.$t('common.disabled')"
          />
        </div>
      </cv-column>
      <cv-column v-else-if="error.getConfiguration">
        <cv-tile light>
          <NsEmptyState :title="$t('error.cannot_retrieve_configuration')">
          </NsEmptyState>
        </cv-tile>
      </cv-column>
      <cv-column v-else-if="!host">
        <cv-tile light>
          <NsEmptyState :title="$t('status.not_configured')"> </NsEmptyState>
        </cv-tile>
      </cv-column>
      <cv-column v-else>
        <cv-tile light>
          <NsEmptyState :title="$t('status.all_services_running')">
            <template #pictogram>
              <CircleCheckPictogram />
            </template>
          </NsEmptyState>
        </cv-tile>
      </cv-column>
    </cv-row>
    <cv-row v-else>
      <cv-column :md="4" :max="4">
        <cv-tile light>
          <cv-skeleton-text
            :paragraph="true"
            :line-count="4"
          ></cv-skeleton-text>
        </cv-tile>
      </cv-column>
    </cv-row>
    <!-- images -->
    <cv-row>
      <cv-column class="page-subtitle">
        <h4>{{ $tc("status.app_images", 2) }}</h4>
      </cv-column>
    </cv-row>
    <cv-row>
      <cv-column>
        <cv-tile light>
          <div v-if="!loading.getStatus">
            <NsEmptyState
              v-if="!status.images.length"
              :title="$t('status.no_images')"
            >
            </NsEmptyState>
            <NsDataTable
              v-else
              :allRows="status.images"
              :columns="i18nImagesTableColumns"
              :rawColumns="imagesTableColumns"
              :sortable="true"
              :pageSizes="[5, 10, 25, 50, 100]"
              :overflow-menu="false"
              isSearchable
              :searchPlaceholder="$t('status.search_images')"
              :searchClearLabel="core.$t('common.clear_search')"
              :noSearchResultsLabel="core.$t('common.no_search_results')"
              :noSearchResultsDescription="
                core.$t('common.no_search_results_description')
              "
              :itemsPerPageLabel="core.$t('pagination.items_per_page')"
              :rangeOfTotalItemsLabel="
                core.$t('pagination.range_of_total_items')
              "
              :ofTotalPagesLabel="core.$t('pagination.of_total_pages')"
              :backwardText="core.$t('pagination.previous_page')"
              :forwardText="core.$t('pagination.next_page')"
              :pageNumberLabel="core.$t('pagination.page_number')"
              @updatePage="imagesTablePage = $event"
            >
              <template slot="data">
                <cv-data-table-row
                  v-for="(row, rowIndex) in imagesTablePage"
                  :key="`${rowIndex}`"
                  :value="`${rowIndex}`"
                >
                  <cv-data-table-cell>
                    <span class="break-word">{{ row.name }}</span>
                  </cv-data-table-cell>
                  <cv-data-table-cell>
                    <span>{{ row.size }}</span>
                  </cv-data-table-cell>
                  <cv-data-table-cell>
                    <span>{{ row.created }}</span>
                  </cv-data-table-cell>
                </cv-data-table-row>
              </template>
            </NsDataTable>
          </div>
          <cv-skeleton-text
            v-else
            :paragraph="true"
            :line-count="5"
          ></cv-skeleton-text>
        </cv-tile>
      </cv-column>
    </cv-row>
    <!-- volumes -->
    <cv-row>
      <cv-column class="page-subtitle">
        <h4>{{ $tc("status.app_volumes", 2) }}</h4>
      </cv-column>
    </cv-row>
    <cv-row>
      <cv-column>
        <cv-tile light>
          <div v-if="!loading.getStatus">
            <NsEmptyState
              v-if="!status.volumes.length"
              :title="$t('status.no_volumes')"
            >
            </NsEmptyState>
            <NsDataTable
              v-else
              :allRows="status.volumes"
              :columns="i18nVolumesTableColumns"
              :rawColumns="volumesTableColumns"
              :sortable="true"
              :pageSizes="[5, 10, 25, 50, 100]"
              :overflow-menu="false"
              isSearchable
              :searchPlaceholder="$t('status.search_volumes')"
              :searchClearLabel="core.$t('common.clear_search')"
              :noSearchResultsLabel="core.$t('common.no_search_results')"
              :noSearchResultsDescription="
                core.$t('common.no_search_results_description')
              "
              :itemsPerPageLabel="core.$t('pagination.items_per_page')"
              :rangeOfTotalItemsLabel="
                core.$t('pagination.range_of_total_items')
              "
              :ofTotalPagesLabel="core.$t('pagination.of_total_pages')"
              :backwardText="core.$t('pagination.previous_page')"
              :forwardText="core.$t('pagination.next_page')"
              :pageNumberLabel="core.$t('pagination.page_number')"
              @updatePage="volumesTablePage = $event"
            >
              <template slot="data">
                <cv-data-table-row
                  v-for="(row, rowIndex) in volumesTablePage"
                  :key="`${rowIndex}`"
                  :value="`${rowIndex}`"
                >
                  <cv-data-table-cell>
                    <span class="break-word">{{ row.name }}</span>
                  </cv-data-table-cell>
                  <cv-data-table-cell>
                    <span>{{ row.mount }}</span>
                  </cv-data-table-cell>
                  <cv-data-table-cell>
                    <span>{{ row.created }}</span>
                  </cv-data-table-cell>
                </cv-data-table-row>
              </template>
            </NsDataTable>
          </div>
          <cv-skeleton-text
            v-else
            :paragraph="true"
            :line-count="5"
          ></cv-skeleton-text>
        </cv-tile>
      </cv-column>
    </cv-row>
    <RestartModuleModal
      :visible="isShownRestartModuleModal"
      :node="status.node"
      @hide="isShownRestartModuleModal = false"
      @restarted="reloadStatus"
    />
  </cv-grid>
</template>

<script>
import to from "await-to-js";
import { mapState } from "vuex";
import {
  QueryParamService,
  TaskService,
  IconService,
  UtilService,
  PageTitleService,
} from "@nethserver/ns8-ui-lib";
import RestartModuleModal from "@/components/RestartModuleModal.vue";
import Restart20 from "@carbon/icons-vue/es/restart/20";

export default {
  name: "Status",
  components: { RestartModuleModal },
  mixins: [
    TaskService,
    QueryParamService,
    IconService,
    UtilService,
    PageTitleService,
  ],
  pageTitle() {
    return this.$t("status.title") + " - " + this.appName;
  },
  data() {
    return {
      q: {
        page: "status",
      },
      urlCheckInterval: null,
      isRedirectChecked: false,
      redirectTimeout: 0,
      Restart20,
      isShownRestartModuleModal: false,
      isRestarted: false,
      host: "",
      status: {
        instance: "",
        services: [],
        images: [],
        volumes: [],
      },
      imagesTablePage: [],
      imagesTableColumns: ["name", "size", "created"],
      volumesTablePage: [],
      volumesTableColumns: ["name", "mount", "created"],
      health: {
        disk: null,
      },
      backupRepositories: [],
      backups: [],
      loading: {
        getStatus: false,
        listBackupRepositories: false,
        listBackups: false,
        getConfiguration: false,
        getHealth: false,
      },
      error: {
        getConfiguration: "",
        getHealth: "",
        getStatus: "",
        listBackupRepositories: "",
        listBackups: "",
      },
    };
  },
  computed: {
    ...mapState(["instanceName", "instanceLabel", "core", "appName"]),
    servicesList() {
      // right after a restart the services are still starting, so only failures count
      const isStoppedShown = !!this.host && !this.isRestarted;
      return this.status.services.filter((service) => {
        // runs once an hour and is idle the rest of the time
        if (service.name === "backuppc-admins") {
          return service.failed;
        }
        // the cluster backup stops the other services and starts them again
        return (
          !this.health.stopped_by_backup &&
          (service.failed || (isStoppedShown && !service.active))
        );
      });
    },
    i18nImagesTableColumns() {
      return this.imagesTableColumns.map((col) => this.$t(`status.${col}`));
    },
    i18nVolumesTableColumns() {
      return this.volumesTableColumns.map((col) => this.$t(`status.${col}`));
    },
    isDiskAlmostFull() {
      return !!this.health.disk && this.health.disk.percent >= 90;
    },
    diskTitle() {
      return this.health.disk
        ? this.$t("status.disk_used", { percent: this.health.disk.percent })
        : "-";
    },
    installationNodeTitle() {
      if (this.status && this.status.node) {
        if (this.status.node_ui_name) {
          return this.status.node_ui_name;
        } else {
          return this.$t("status.node") + " " + this.status.node;
        }
      } else {
        return "-";
      }
    },
    installationNodeTitleTooltip() {
      if (this.status && this.status.node_ui_name) {
        return this.$t("status.node") + " " + this.status.node;
      } else {
        return "";
      }
    },
  },
  beforeRouteEnter(to, from, next) {
    next((vm) => {
      vm.watchQueryData(vm);
      vm.urlCheckInterval = vm.initUrlBindingForApp(vm, vm.q.page);
    });
  },
  beforeRouteLeave(to, from, next) {
    clearInterval(this.urlCheckInterval);
    next();
  },
  mounted() {
    this.redirectTimeout = setTimeout(
      () => (this.isRedirectChecked = true),
      200
    );
  },
  beforeUnmount() {
    clearTimeout(this.redirectTimeout);
  },
  created() {
    this.getConfiguration();
    this.getStatus();
    this.getHealth();
    this.listBackupRepositories();
  },
  methods: {
    goToNodeDetails() {
      if (this.status && this.status.node) {
        this.core.$router.push(`/nodes/${this.status.node}`);
      }
    },
    reloadStatus() {
      this.isRestarted = true;
      this.getStatus();
      this.getHealth();
    },
    byteFormat(value) {
      return this.$options.filters.byteFormat(value);
    },
    goToWebapp() {
      window.open(`https://${this.host}`, "_blank");
    },
    async getConfiguration() {
      this.loading.getConfiguration = true;
      this.error.getConfiguration = "";
      const taskAction = "get-configuration";
      const eventId = this.getUuid();

      // register to task error
      this.core.$root.$once(
        `${taskAction}-aborted-${eventId}`,
        this.getConfigurationAborted
      );

      // register to task completion
      this.core.$root.$once(
        `${taskAction}-completed-${eventId}`,
        this.getConfigurationCompleted
      );

      const res = await to(
        this.createModuleTaskForApp(this.instanceName, {
          action: taskAction,
          extra: {
            title: this.$t("action." + taskAction),
            isNotificationHidden: true,
            eventId,
          },
        })
      );
      const err = res[0];

      if (err) {
        console.error(`error creating task ${taskAction}`, err);
        this.error.getConfiguration = this.getErrorMessage(err);
        this.loading.getConfiguration = false;
        return;
      }
    },
    getConfigurationAborted(taskResult, taskContext) {
      console.error(`${taskContext.action} aborted`, taskResult);
      this.error.getConfiguration = this.$t("error.generic_error");
      this.loading.getConfiguration = false;
    },
    getConfigurationCompleted(taskContext, taskResult) {
      const config = taskResult.output;
      this.host = config.host;
      this.loading.getConfiguration = false;
    },
    async getStatus() {
      this.loading.getStatus = true;
      this.error.getStatus = "";
      const taskAction = "get-status";
      const eventId = this.getUuid();

      // register to task error
      this.core.$root.$once(
        `${taskAction}-aborted-${eventId}`,
        this.getStatusAborted
      );

      // register to task completion
      this.core.$root.$once(
        `${taskAction}-completed-${eventId}`,
        this.getStatusCompleted
      );

      const res = await to(
        this.createModuleTaskForApp(this.instanceName, {
          action: taskAction,
          extra: {
            title: this.$t("action." + taskAction),
            isNotificationHidden: true,
            eventId,
          },
        })
      );
      const err = res[0];

      if (err) {
        console.error(`error creating task ${taskAction}`, err);
        this.error.getStatus = this.getErrorMessage(err);
        this.loading.getStatus = false;
        return;
      }
    },
    getStatusAborted(taskResult, taskContext) {
      console.error(`${taskContext.action} aborted`, taskResult);
      this.error.getStatus = this.$t("error.generic_error");
      this.loading.getStatus = false;
    },
    getStatusCompleted(taskContext, taskResult) {
      this.status = taskResult.output;
      this.loading.getStatus = false;
    },
    async getHealth() {
      this.loading.getHealth = true;
      this.error.getHealth = "";
      const taskAction = "get-health";
      const eventId = this.getUuid();

      // register to task error
      this.core.$root.$once(
        `${taskAction}-aborted-${eventId}`,
        this.getHealthAborted
      );

      // register to task completion
      this.core.$root.$once(
        `${taskAction}-completed-${eventId}`,
        this.getHealthCompleted
      );

      const res = await to(
        this.createModuleTaskForApp(this.instanceName, {
          action: taskAction,
          extra: {
            title: this.$t("action." + taskAction),
            isNotificationHidden: true,
            eventId,
          },
        })
      );
      const err = res[0];

      if (err) {
        console.error(`error creating task ${taskAction}`, err);
        this.error.getHealth = this.getErrorMessage(err);
        this.loading.getHealth = false;
        return;
      }
    },
    getHealthAborted(taskResult, taskContext) {
      console.error(`${taskContext.action} aborted`, taskResult);
      this.error.getHealth = this.$t("error.generic_error");
      this.loading.getHealth = false;
    },
    getHealthCompleted(taskContext, taskResult) {
      this.health = taskResult.output;
      this.loading.getHealth = false;
    },
    async listBackupRepositories() {
      this.loading.listBackupRepositories = true;
      this.error.listBackupRepositories = "";
      const taskAction = "list-backup-repositories";
      const eventId = this.getUuid();

      // register to task error
      this.core.$root.$once(
        `${taskAction}-aborted-${eventId}`,
        this.listBackupRepositoriesAborted
      );

      // register to task completion
      this.core.$root.$once(
        `${taskAction}-completed-${eventId}`,
        this.listBackupRepositoriesCompleted
      );

      const res = await to(
        this.createClusterTaskForApp({
          action: taskAction,
          extra: {
            title: this.$t("action." + taskAction),
            isNotificationHidden: true,
            eventId,
          },
        })
      );
      const err = res[0];

      if (err) {
        console.error(`error creating task ${taskAction}`, err);
        this.error.listBackupRepositories = this.getErrorMessage(err);
        this.loading.listBackupRepositories = false;
        return;
      }
    },
    listBackupRepositoriesAborted(taskResult, taskContext) {
      console.error(`${taskContext.action} aborted`, taskResult);
      this.error.listBackupRepositories = this.$t("error.generic_error");
      this.loading.listBackupRepositories = false;
    },
    listBackupRepositoriesCompleted(taskContext, taskResult) {
      let backupRepositories = taskResult.output.repositories.sort(
        this.sortByProperty("name")
      );
      this.backupRepositories = backupRepositories;
      this.loading.listBackupRepositories = false;
      this.listBackups();
    },
    async listBackups() {
      this.loading.listBackups = true;
      this.error.listBackups = "";
      const taskAction = "list-backups";
      const eventId = this.getUuid();

      // register to task error
      this.core.$root.$once(
        `${taskAction}-aborted-${eventId}`,
        this.listBackupsAborted
      );

      // register to task completion
      this.core.$root.$once(
        `${taskAction}-completed-${eventId}`,
        this.listBackupsCompleted
      );

      const res = await to(
        this.createClusterTaskForApp({
          action: taskAction,
          extra: {
            title: this.$t("action." + taskAction),
            isNotificationHidden: true,
            eventId,
          },
        })
      );
      const err = res[0];

      if (err) {
        console.error(`error creating task ${taskAction}`, err);
        this.error.listBackups = this.getErrorMessage(err);
        this.loading.listBackups = false;
        return;
      }
    },
    listBackupsAborted(taskResult, taskContext) {
      console.error(`${taskContext.action} aborted`, taskResult);
      this.error.listBackups = this.$t("error.generic_error");
      this.loading.listBackups = false;
    },
    listBackupsCompleted(taskContext, taskResult) {
      let backups = taskResult.output.backups;
      backups.sort(this.sortByProperty("name"));

      // get repository name
      for (const backup of backups) {
        const repo = this.backupRepositories.find(
          (r) => r.id == backup.repository
        );

        if (repo) {
          backup.repoName = repo.name;
        }
      }
      this.backups = backups;
      this.loading.listBackups = false;
    },
  },
};
</script>

<style scoped lang="scss">
@import "../styles/carbon-utils";

// Same spacing as the core cluster status cards
.card-rows {
  min-width: 0;
  display: flex;
  flex-direction: column;
  text-align: center;
}

.card-row {
  margin-bottom: $spacing-05;
  display: flex;
  justify-content: center;
}

.card-row:last-child {
  margin-bottom: 0;
}

.muted {
  display: block;
  min-width: 0;
  max-width: 100%;
  color: $text-02;
}

.disk-bar {
  max-width: 12rem;
}

.break-word {
  word-wrap: break-word;
  overflow-wrap: anywhere;
}
</style>
