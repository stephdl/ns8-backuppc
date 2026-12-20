<!--
  Copyright (C) 2022 Nethesis S.r.l.
  SPDX-License-Identifier: GPL-3.0-or-later
-->
<template>
  <cv-grid fullWidth>
    <cv-row>
      <cv-column class="page-title">
        <h2>{{ $t("settings.title") }}</h2>
      </cv-column>
    </cv-row>
    <cv-row v-if="error.getConfiguration">
      <cv-column>
        <NsInlineNotification
          kind="error"
          :title="$t('action.get-configuration')"
          :description="error.getConfiguration"
          :showCloseButton="false"
        />
      </cv-column>
    </cv-row>
    <cv-row>
      <cv-column>
        <cv-tile light>
          <cv-form @submit.prevent="configureModule">
            <h4 class="mg-bottom-sm">{{ $t("settings.web_access_title") }}</h4>
            <NsTextInput
              :label="$t('settings.backuppc_fqdn')"
              placeholder="backuppc.example.org"
              v-model.trim="host"
              :helper-text="$t('settings.backuppc_fqdn_helper')"
              class="mg-bottom maxwidth"
              :invalid-message="$t(error.host)"
              :disabled="loading.getConfiguration || loading.configureModule"
              ref="host"
            >
            </NsTextInput>
            <NsToggle
              value="letsEncrypt"
              :label="core.$t('apps_lets_encrypt.request_https_certificate')"
              v-model="isLetsEncryptEnabled"
              :disabled="loading.getConfiguration || loading.configureModule"
              class="mg-bottom"
            >
              <template #tooltip>
                <div class="mg-bottom-sm">
                  {{ core.$t("apps_lets_encrypt.lets_encrypt_tips") }}
                </div>
                <div class="mg-bottom-sm">
                  <cv-link @click="goToCertificates">
                    {{ core.$t("apps_lets_encrypt.go_to_tls_certificates") }}
                  </cv-link>
                </div>
              </template>
              <template slot="text-left">{{
                $t("settings.disabled")
              }}</template>
              <template slot="text-right">{{
                $t("settings.enabled")
              }}</template>
            </NsToggle>
            <h4 class="mg-bottom-sm">
              {{ $t("settings.authentication_title") }}
            </h4>
            <NsComboBox
              v-model.trim="ldap_domain"
              :autoFilter="true"
              :autoHighlight="true"
              :title="$t('settings.user_domains_list')"
              :label="$t('settings.choose_user_domain')"
              :options="user_domains_list"
              :userInputLabel="core.$t('settings.choose_user_domain')"
              :acceptUserInput="false"
              :showItemType="true"
              :invalid-message="$t(error.ldap_domain)"
              :disabled="loading.getConfiguration || loading.configureModule"
              tooltipAlignment="start"
              tooltipDirection="top"
              class="mg-bottom maxwidth"
              ref="ldap_domain"
            >
              <template slot="tooltip">
                {{ $t("settings.choose_the_user_domain_to_use") }}
              </template>
            </NsComboBox>
            <NsTextInput
              v-if="ldap_domain && ldap_domain !== 'basic'"
              :label="$t('settings.admin_group')"
              v-model.trim="admin_group"
              :helper-text="$t('settings.admin_group_helper')"
              class="mg-bottom maxwidth"
              :invalid-message="$t(error.admin_group)"
              :disabled="loading.getConfiguration || loading.configureModule"
              ref="admin_group"
            >
              <template #tooltip>
                {{ $t("settings.admin_group_tooltip") }}
              </template>
            </NsTextInput>
            <template v-if="ldap_domain === 'basic'">
              <NsTextInput
                :label="$t('settings.auth_username')"
                placeholder="backuppc"
                v-model.trim="auth_user"
                :helper-text="$t('settings.auth_username_helper')"
                class="mg-bottom maxwidth"
                :invalid-message="$t(error.auth_user)"
                :disabled="loading.getConfiguration || loading.configureModule"
                ref="auth_user"
              >
              </NsTextInput>
              <NsTextInput
                type="password"
                :label="$t('settings.auth_password')"
                v-model.trim="auth_pass"
                :helper-text="
                  storedBasic
                    ? $t('settings.auth_password_keep_helper')
                    : $t('settings.auth_password_helper')
                "
                :password-hide-label="core.$t('password.hide_password')"
                :password-show-label="core.$t('password.show_password')"
                autocomplete="new-password"
                class="mg-bottom maxwidth"
                :invalid-message="$t(error.auth_pass)"
                :disabled="loading.getConfiguration || loading.configureModule"
                ref="auth_pass"
              >
              </NsTextInput>
            </template>
            <cv-accordion class="mg-bottom maxwidth">
              <cv-accordion-item :open="isAdvancedOpen">
                <template slot="title">{{ $t("settings.advanced") }}</template>
                <template slot="content">
                  <NsToggle
                    value="backupPool"
                    :label="$t('settings.backup_pool')"
                    v-model="isBackupPoolEnabled"
                    :disabled="
                      loading.getConfiguration || loading.configureModule
                    "
                  >
                    <template slot="text-left">{{
                      $t("settings.disabled")
                    }}</template>
                    <template slot="text-right">{{
                      $t("settings.enabled")
                    }}</template>
                  </NsToggle>
                  <div class="bx--form__helper-text">
                    {{ $t("settings.backup_pool_helper") }}
                  </div>
                </template>
              </cv-accordion-item>
            </cv-accordion>
            <NsInlineNotification
              v-if="error.configureModule"
              kind="error"
              :title="$t('action.configure-module')"
              :description="error.configureModule"
              :showCloseButton="false"
              class="mg-bottom maxwidth"
            />
            <NsButton
              kind="primary"
              :icon="Save20"
              :loading="loading.configureModule"
              :disabled="loading.getConfiguration || loading.configureModule"
              >{{ $t("settings.save") }}</NsButton
            >
          </cv-form>
        </cv-tile>
      </cv-column>
    </cv-row>
  </cv-grid>
</template>

<script>
import to from "await-to-js";
import { mapState } from "vuex";
import {
  QueryParamService,
  UtilService,
  TaskService,
  IconService,
  PageTitleService,
} from "@nethserver/ns8-ui-lib";

export default {
  name: "Settings",
  mixins: [
    TaskService,
    IconService,
    UtilService,
    QueryParamService,
    PageTitleService,
  ],
  pageTitle() {
    return this.$t("settings.title") + " - " + this.appName;
  },
  data() {
    return {
      q: {
        page: "settings",
      },
      urlCheckInterval: null,
      host: "",
      auth_user: "backuppc",
      auth_pass: "",
      storedBasic: false,
      isAdvancedOpen: false,
      ldap_domain: "",
      user_domains_list: [],
      isLetsEncryptEnabled: false,
      isBackupPoolEnabled: false,
      admin_group: "",
      loading: {
        getConfiguration: false,
        configureModule: false,
      },
      error: {
        getConfiguration: "",
        configureModule: "",
        host: "",
        lets_encrypt: "",
        admin_group: "",
        auth_user: "",
        auth_pass: "",
        ldap_domain: "",
      },
    };
  },
  computed: {
    ...mapState(["instanceName", "core", "appName"]),
  },
  created() {
    this.getConfiguration();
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
  methods: {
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
      this.isLetsEncryptEnabled = config.lets_encrypt;
      this.isBackupPoolEnabled = config.backup_pool;
      this.isAdvancedOpen = !!config.backup_pool;
      // a new install has no host yet, so suggest the usual AD admin group
      this.admin_group = config.host ? config.admin_group : "domain admins";
      this.auth_user = config.auth_user;
      // the password is never returned, an empty field keeps the stored one
      this.auth_pass = "";
      this.storedBasic = config.ldap_domain === "basic";
      this.$nextTick(() => {
        this.ldap_domain = config.ldap_domain;
      });
      this.user_domains_list = config.user_domains_list;
      this.user_domains_list.unshift({
        name: "basic",
        label: this.$t("settings.basic_authentication"),
        value: "basic",
      });
      this.loading.getConfiguration = false;
      this.focusElement("host");
    },
    goToCertificates() {
      this.core.$router.push("/settings/tls-certificates");
    },
    validateConfigureModule() {
      this.clearErrors(this);

      let isValidationOk = true;
      if (!this.host) {
        this.error.host = "common.required";

        if (isValidationOk) {
          this.focusElement("host");
        }
        isValidationOk = false;
      }
      if (!this.ldap_domain) {
        this.error.ldap_domain = "common.required";

        if (isValidationOk) {
          this.focusElement("ldap_domain");
        }
        isValidationOk = false;
      }
      if (this.ldap_domain === "basic" && !this.auth_user) {
        this.error.auth_user = "common.required";

        if (isValidationOk) {
          this.focusElement("auth_user");
        }
        isValidationOk = false;
      }
      if (
        this.ldap_domain === "basic" &&
        !this.storedBasic &&
        !this.auth_pass
      ) {
        this.error.auth_pass = "common.required";

        if (isValidationOk) {
          this.focusElement("auth_pass");
        }
        isValidationOk = false;
      }
      // verify the password is > 8 characters
      if (this.auth_pass && this.auth_pass.length < 8) {
        this.error.auth_pass = "common.password_length";

        if (isValidationOk) {
          this.focusElement("auth_pass");
        }
        isValidationOk = false;
      }
      return isValidationOk;
    },
    configureModuleValidationFailed(validationErrors) {
      this.loading.configureModule = false;
      let focusAlreadySet = false;

      for (const validationError of validationErrors) {
        const param = validationError.parameter;
        // set i18n error message
        this.error[param] =
          validationError.error === "auth_pass_required"
            ? "common.required"
            : this.$t("settings." + validationError.error);

        if (!focusAlreadySet) {
          this.focusElement(param);
          focusAlreadySet = true;
        }
      }
    },
    async configureModule() {
      this.error.test_imap = false;
      this.error.test_smtp = false;
      const isValidationOk = this.validateConfigureModule();
      if (!isValidationOk) {
        return;
      }

      this.loading.configureModule = true;
      const taskAction = "configure-module";
      const eventId = this.getUuid();

      // register to task error
      this.core.$root.$once(
        `${taskAction}-aborted-${eventId}`,
        this.configureModuleAborted
      );

      // register to task validation
      this.core.$root.$once(
        `${taskAction}-validation-failed-${eventId}`,
        this.configureModuleValidationFailed
      );

      // register to task completion
      this.core.$root.$once(
        `${taskAction}-completed-${eventId}`,
        this.configureModuleCompleted
      );
      const res = await to(
        this.createModuleTaskForApp(this.instanceName, {
          action: taskAction,
          data: {
            host: this.host,
            lets_encrypt: this.isLetsEncryptEnabled,
            backup_pool: this.isBackupPoolEnabled,
            auth_user: this.auth_user,
            auth_pass: this.auth_pass,
            ldap_domain: this.ldap_domain,
            admin_group: this.admin_group,
          },
          extra: {
            title: this.$t("settings.instance_configuration", {
              instance: this.instanceName,
            }),
            description: this.$t("settings.configuring"),
            eventId,
          },
        })
      );
      const err = res[0];

      if (err) {
        console.error(`error creating task ${taskAction}`, err);
        this.error.configureModule = this.getErrorMessage(err);
        this.loading.configureModule = false;
        return;
      }
    },
    configureModuleAborted(taskResult, taskContext) {
      console.error(`${taskContext.action} aborted`, taskResult);
      this.error.configureModule = this.$t("error.generic_error");
      this.loading.configureModule = false;
    },
    configureModuleCompleted() {
      this.loading.configureModule = false;

      // reload configuration
      this.getConfiguration();
    },
  },
};
</script>

<style scoped lang="scss">
@import "../styles/carbon-utils";
.mg-bottom {
  margin-bottom: $spacing-06;
}

.mg-bottom-sm {
  margin-bottom: $spacing-03;
}

.maxwidth {
  max-width: 38rem;
}
</style>
