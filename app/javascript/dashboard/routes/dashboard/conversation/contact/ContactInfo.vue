<script>
import 'flag-icons/css/flag-icons.min.css';
import { toRef } from 'vue';
import { mapGetters } from 'vuex';
import { useAlert } from 'dashboard/composables';
import {
  DuplicateContactException,
  ExceptionWithMessage,
} from 'shared/helpers/CustomErrors';
import { dynamicTime } from 'shared/helpers/timeHelper';
import { useAdmin } from 'dashboard/composables/useAdmin';
import ContactInfoRow from './ContactInfoRow.vue';
import Avatar from 'next/avatar/Avatar.vue';
import ContactPhotoViewer from 'dashboard/components-next/Contacts/ContactPhotoViewer.vue';
import { useContactPhoto } from 'dashboard/composables/useContactPhoto';
import SocialIcons from './SocialIcons.vue';
import EditContact from './EditContact.vue';
import ContactMergeModal from 'dashboard/modules/contact/ContactMergeModal.vue';
import ContactDeleteModal from 'dashboard/modules/contact/ContactDeleteModal.vue';
import ComposeConversation from 'dashboard/components-next/NewConversation/ComposeConversation.vue';
import NextButton from 'dashboard/components-next/button/Button.vue';
import VoiceCallButton from 'dashboard/components-next/Contacts/VoiceCallButton.vue';
import InlineInput from 'dashboard/components-next/inline-input/InlineInput.vue';
import ConversationAiStatus from 'dashboard/components/widgets/conversation/ConversationAiStatus.vue';
import PickupContactName from 'dashboard/components-next/Conversation/Pickups/PickupContactName.vue';
import PickupContactActions from 'dashboard/components-next/Conversation/Pickups/PickupContactActions.vue';
import PickupScheduleDates from 'dashboard/components-next/Conversation/Pickups/PickupScheduleDates.vue';
import { getOriginalAvatarUrl } from 'dashboard/helper/avatarUrl';
import {
  formatLocalPhone,
  isWhatsappJid,
  localPhone,
} from 'dashboard/helper/rottaPhone';

export default {
  components: {
    NextButton,
    ContactInfoRow,
    EditContact,
    Avatar,
    ContactPhotoViewer,
    ComposeConversation,
    SocialIcons,
    ContactMergeModal,
    ContactDeleteModal,
    VoiceCallButton,
    InlineInput,
    ConversationAiStatus,
    PickupContactName,
    PickupContactActions,
    PickupScheduleDates,
  },
  props: {
    contact: {
      type: Object,
      default: () => ({}),
    },
    showAvatar: {
      type: Boolean,
      default: true,
    },
  },
  emits: ['panelClose'],
  setup(props) {
    const { isAdmin } = useAdmin();
    const { fullUrl: fullPhotoUrl, load: loadFullPhoto } = useContactPhoto(
      toRef(props, 'contact')
    );
    return {
      isAdmin,
      fullPhotoUrl,
      loadFullPhoto,
    };
  },
  data() {
    return {
      showEditModal: false,
      showAvatarModal: false,
      isEditingName: false,
      editName: '',
    };
  },
  computed: {
    ...mapGetters({
      uiFlags: 'contacts/getUIFlags',
      currentChat: 'getSelectedChat',
    }),
    contactProfileLink() {
      return `/app/accounts/${this.$route.params.accountId}/contacts/${this.contact.id}`;
    },
    additionalAttributes() {
      return this.contact.additional_attributes || {};
    },
    location() {
      const {
        country = '',
        city = '',
        country_code: countryCode,
      } = this.additionalAttributes;
      const cityAndCountry = [city, country].filter(item => !!item).join(', ');

      if (!cityAndCountry) {
        return '';
      }
      return this.findCountryFlag(countryCode, cityAndCountry);
    },
    socialProfiles() {
      const {
        social_profiles: socialProfiles,
        screen_name: twitterScreenName,
        social_telegram_user_name: telegramUsername,
      } = this.additionalAttributes;

      const telegram = socialProfiles?.telegram || telegramUsername || '';
      const twitter = socialProfiles?.twitter || twitterScreenName || '';

      return {
        ...(socialProfiles || {}),
        twitter,
        telegram,
      };
    },
    phoneDisplay() {
      return formatLocalPhone(this.contact.phone_number);
    },
    phoneForTeam() {
      return localPhone(this.contact.phone_number);
    },
    identifierIsWhatsapp() {
      return isWhatsappJid(this.contact.identifier);
    },
    avatarUrl() {
      return getOriginalAvatarUrl(
        this.contact.avatar_url || this.contact.thumbnail
      );
    },
  },
  watch: {
    'contact.id': {
      handler(id) {
        this.$store.dispatch('contacts/fetchContactableInbox', id);
      },
      immediate: true,
    },
  },
  methods: {
    dynamicTime,
    toggleEditModal() {
      this.showEditModal = !this.showEditModal;
    },
    openAvatar() {
      if (!this.avatarUrl) return;
      this.showAvatarModal = true;
      this.loadFullPhoto();
    },
    closeAvatar() {
      this.showAvatarModal = false;
    },
    findCountryFlag(countryCode, cityAndCountry) {
      try {
        if (!countryCode) {
          return `${cityAndCountry} 🌎`;
        }

        const code = countryCode?.toLowerCase();
        return `${cityAndCountry} <span class="fi fi-${code} size-3.5"></span>`;
      } catch (error) {
        return '';
      }
    },
    startEditingName() {
      this.editName = this.contact.name || '';
      this.isEditingName = true;
      this.$nextTick(() => {
        this.$refs.nameInput?.focus();
      });
    },
    saveNameEdit() {
      if (!this.isEditingName) return;
      this.isEditingName = false;
      const trimmed = this.editName.trim();
      if (trimmed && trimmed !== this.contact.name) {
        this.updateContactField({ name: trimmed });
      }
    },
    cancelNameEdit() {
      this.isEditingName = false;
    },
    onFieldUpdate(field, value) {
      this.updateContactField({ [field]: value });
    },
    async updateContactField(attrs) {
      const contactId = this.contact.id;
      try {
        await this.$store.dispatch('contacts/update', {
          id: contactId,
          ...attrs,
        });
        useAlert(this.$t('CONTACT_FORM.SUCCESS_MESSAGE'));
        await this.$store.dispatch('contacts/fetchContactableInbox', contactId);
      } catch (error) {
        if (error instanceof DuplicateContactException) {
          const detail = error.contactErrorDetail;
          if (detail) {
            useAlert(detail);
          } else {
            const invalidAttrs = Array.isArray(error.data) ? error.data : [];
            if (invalidAttrs.includes('email')) {
              useAlert(this.$t('CONTACT_FORM.FORM.EMAIL_ADDRESS.DUPLICATE'));
            } else if (invalidAttrs.includes('phone_number')) {
              useAlert(this.$t('CONTACT_FORM.FORM.PHONE_NUMBER.DUPLICATE'));
            } else {
              useAlert(this.$t('CONTACT_FORM.ERROR_MESSAGE'));
            }
          }
        } else if (error instanceof ExceptionWithMessage) {
          useAlert(error.data);
        } else {
          useAlert(error.message || this.$t('CONTACT_FORM.ERROR_MESSAGE'));
        }
      }
    },
  },
};
</script>

<template>
  <div class="relative items-center w-full p-4">
    <div class="flex flex-col w-full gap-2 text-left rtl:text-right">
      <div class="rotta-profile-hero">
        <button
          v-if="showAvatar"
          type="button"
          class="rotta-profile-avatar-button"
          :class="{ 'rotta-profile-avatar-button--clickable': avatarUrl }"
          :disabled="!avatarUrl"
          :aria-label="
            avatarUrl ? `Abrir foto de perfil de ${contact.name}` : undefined
          "
          :title="avatarUrl ? 'Abrir foto do perfil' : undefined"
          @click="openAvatar"
        >
          <Avatar
            :src="avatarUrl"
            :name="contact.name"
            :status="contact.availability_status"
            :size="96"
            rounded-full
            hide-offline-status
          />
        </button>
      </div>

      <div class="flex flex-col items-start gap-1.5 min-w-0 w-full">
        <div
          v-if="showAvatar"
          class="rotta-profile-identity flex flex-col items-center w-full min-w-0 gap-1"
        >
          <div
            class="group/name flex items-center justify-center min-w-0 gap-2"
          >
            <InlineInput
              v-if="isEditingName"
              ref="nameInput"
              v-model="editName"
              custom-input-class="!text-base !font-medium !w-auto max-w-full [field-sizing:content]"
              class="!w-fit min-w-0"
              @enter-press="saveNameEdit"
              @escape-press="cancelNameEdit"
              @blur="saveNameEdit"
            />
            <h3
              v-else
              class="flex-shrink max-w-full min-w-0 my-0 text-[1.0625rem] font-semibold tracking-[-0.01em] capitalize break-words text-n-slate-12 cursor-pointer hover:text-n-slate-12/80"
              :title="$t('CONTACT_PANEL.CLICK_TO_EDIT')"
              @click="startEditingName"
            >
              <PickupContactName
                :name="contact.name"
                :suffix="contact.custom_attributes?.rotta_pickup_name_suffix"
                :show-date="!currentChat?.labels?.includes('clientes-fechados')"
                :allow-legacy="
                  currentChat?.labels?.includes('clientes-fechados')
                "
              />
            </h3>
            <ConversationAiStatus
              v-if="currentChat?.id"
              :conversation-id="currentChat.id"
              density="profile"
            />
            <NextButton
              ghost
              xs
              slate
              icon="i-lucide-pencil"
              :title="$t('CONTACT_PANEL.CLICK_TO_EDIT')"
              class="flex-shrink-0 -mx-1 opacity-0 transition-opacity"
              :class="
                isEditingName
                  ? 'invisible'
                  : 'group-hover/name:opacity-100 focus-visible:opacity-100'
              "
              @click="startEditingName"
            />
          </div>
          <span v-if="phoneDisplay" class="rotta-profile-phone">
            {{ phoneDisplay }}
          </span>
          <div class="flex flex-row items-center gap-2">
            <span
              v-if="contact.created_at"
              v-tooltip.left="
                `${$t('CONTACT_PANEL.CREATED_AT_LABEL')} ${dynamicTime(
                  contact.created_at
                )}`
              "
              class="i-lucide-info text-sm text-n-slate-10"
            />
            <a
              :href="contactProfileLink"
              target="_blank"
              rel="noopener nofollow noreferrer"
              class="leading-3"
            >
              <span class="i-lucide-external-link text-sm text-n-slate-10" />
            </a>
          </div>
        </div>

        <PickupScheduleDates
          v-if="currentChat?.labels?.includes('clientes-fechados')"
          :name="contact.name"
          :suffix="contact.custom_attributes?.rotta_pickup_name_suffix"
          :schedule="currentChat.rotta_pickup"
          class="w-full"
        />
        <PickupContactActions
          v-if="
            currentChat?.id &&
            currentChat?.labels?.includes('clientes-fechados')
          "
          :key="currentChat.id"
          :conversation-id="currentChat.id"
          :schedule="currentChat.rotta_pickup"
        />
        <p v-if="additionalAttributes.description" class="break-words mb-0.5">
          {{ additionalAttributes.description }}
        </p>
        <div class="rotta-contact-card">
          <ContactInfoRow
            :href="contact.phone_number ? `tel:${contact.phone_number}` : ''"
            :value="contact.phone_number"
            :display-value="phoneForTeam"
            icon="call"
            emoji="📞"
            :title="$t('CONTACT_PANEL.PHONE_NUMBER')"
            show-copy
            editable
            @update="value => onFieldUpdate('phone_number', value)"
          />
          <ContactInfoRow
            :href="contact.email ? `mailto:${contact.email}` : ''"
            :value="contact.email"
            icon="mail"
            emoji="✉️"
            :title="$t('CONTACT_PANEL.EMAIL_ADDRESS')"
            show-copy
            editable
            @update="value => onFieldUpdate('email', value)"
          />
          <ContactInfoRow
            v-if="contact.identifier && !identifierIsWhatsapp"
            :value="contact.identifier"
            icon="contact-identify"
            emoji="🪪"
            :title="$t('CONTACT_PANEL.IDENTIFIER')"
          />
          <ContactInfoRow
            v-if="additionalAttributes.company_name"
            :value="additionalAttributes.company_name"
            icon="building-bank"
            emoji="🏢"
            :title="$t('CONTACT_PANEL.COMPANY')"
            editable
            @update="
              value =>
                updateContactField({
                  additional_attributes: {
                    ...additionalAttributes,
                    company_name: value,
                  },
                })
            "
          />
          <ContactInfoRow
            v-if="location || additionalAttributes.location"
            :value="location || additionalAttributes.location"
            icon="map"
            emoji="🌍"
            :title="$t('CONTACT_PANEL.LOCATION')"
            html
          />
        </div>
        <SocialIcons :social-profiles="socialProfiles" />
      </div>
      <div class="flex items-center w-full mt-0.5 gap-2">
        <ComposeConversation :contact-id="String(contact.id)">
          <template #trigger>
            <NextButton
              :label="$t('CONTACT_PANEL.NEW_MESSAGE')"
              icon="i-ph-whatsapp-logo"
              teal
              faded
              sm
            />
          </template>
        </ComposeConversation>
        <VoiceCallButton
          :phone="contact.phone_number"
          :contact-id="contact.id"
          :conversation-id="currentChat?.id"
          icon="i-lucide-phone"
          sm
          faded
          slate
          :tooltip-label="$t('CONTACT_PANEL.CALL')"
        />
        <NextButton
          v-tooltip.top-end="$t('EDIT_CONTACT.BUTTON_LABEL')"
          icon="i-ph-pencil-simple"
          slate
          faded
          sm
          @click="toggleEditModal"
        />
        <ContactMergeModal :primary-contact="contact">
          <template #trigger>
            <NextButton
              v-tooltip.top-end="$t('CONTACT_PANEL.MERGE_CONTACT')"
              icon="i-ph-arrows-merge"
              slate
              faded
              sm
              :disabled="uiFlags.isMerging"
            />
          </template>
        </ContactMergeModal>
        <ContactDeleteModal
          v-if="isAdmin"
          :contact="contact"
          @deleted="$emit('panelClose')"
        >
          <template #trigger>
            <NextButton
              v-tooltip.top-end="$t('DELETE_CONTACT.BUTTON_LABEL')"
              icon="i-ph-trash"
              slate
              faded
              sm
              ruby
              :disabled="uiFlags.isDeleting"
            />
          </template>
        </ContactDeleteModal>
      </div>
      <EditContact
        :show="showEditModal"
        :contact="contact"
        @cancel="toggleEditModal"
      />

      <ContactPhotoViewer
        v-if="showAvatarModal"
        :preview="contact.thumbnail || avatarUrl"
        :full="fullPhotoUrl"
        :name="contact.name"
        :phone="contact.phone_number"
        @close="closeAvatar"
      />
    </div>
  </div>
</template>

<style scoped>
.rotta-contact-card {
  width: 100%;
  margin-top: 0.5rem;
  overflow: hidden;
  @apply bg-n-solid-1 border border-n-weak;
  border-radius: 0.875rem;
  box-shadow: 0 1px 2px rgb(15 23 42 / 0.04);
}

.rotta-profile-hero {
  display: flex;
  justify-content: center;
  padding-top: 0.5rem;
}

.rotta-profile-avatar-button {
  padding: 0;
  background: transparent;
  border: 0;
  border-radius: 999px;
  box-shadow:
    0 0 0 3px rgb(var(--solid-1)),
    0 0 0 4px rgb(var(--slate-12) / 0.08),
    0 8px 24px rgb(0 0 0 / 0.12);
  transition: transform 200ms cubic-bezier(0.23, 1, 0.32, 1);
}

@media (hover: hover) and (pointer: fine) {
  .rotta-profile-avatar-button--clickable:hover {
    transform: scale(1.03);
  }
}

.rotta-profile-identity {
  padding-bottom: 0.5rem;
  text-align: center;
}

.rotta-profile-phone {
  font-size: 0.9375rem;
  color: rgb(var(--slate-11));
  font-variant-numeric: tabular-nums;
}

.rotta-profile-avatar-button--clickable {
  cursor: zoom-in;
}

.rotta-profile-avatar-button--clickable:focus-visible {
  outline: 2px solid rgb(var(--brand));
  outline-offset: 3px;
}
</style>
