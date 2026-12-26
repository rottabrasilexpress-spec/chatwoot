// [NOTE][DEPRECATED] This method is to be deprecated, please do not add new components to this file.
/* eslint no-plusplus: 0 */
import { defineAsyncComponent } from 'vue';
import ConfirmDeleteModal from './widgets/modal/ConfirmDeleteModal.vue';
import ConfirmModal from './widgets/modal/ConfirmationModal.vue';
import DeleteModal from './widgets/modal/DeleteModal.vue';
import DropdownItem from 'shared/components/ui/dropdown/DropdownItem.vue';
import DropdownMenu from 'shared/components/ui/dropdown/DropdownMenu.vue';
import FeatureToggle from './widgets/FeatureToggle.vue';
import Input from './widgets/forms/Input.vue';
import Label from './ui/Label.vue';
import LoadingState from './widgets/LoadingState.vue';
import ModalHeader from './ModalHeader.vue';
import Modal from './Modal.vue';
import Spinner from 'shared/components/Spinner.vue';
import Tabs from './ui/Tabs/Tabs.vue';
import TabsItem from './ui/Tabs/TabsItem.vue';

// Heavy and off the first screen: they come on their own, and idlePreload.js brings
// them in while the page is idle, so opening one does not wait.
const loadCode = () => import('./Code.vue');
const loadColorPicker = () => import('./widgets/ColorPicker.vue');
const loadPhoneInput = () => import('./widgets/forms/PhoneInput.vue');
const loadDatePicker = () => import('./ui/DatePicker/DatePicker.vue');

export const uiKitLoaders = [
  loadPhoneInput,
  loadDatePicker,
  loadColorPicker,
  loadCode,
];

const Code = defineAsyncComponent(loadCode);
const ColorPicker = defineAsyncComponent(loadColorPicker);
const PhoneInput = defineAsyncComponent(loadPhoneInput);
const DatePicker = defineAsyncComponent(loadDatePicker);

const WootUIKit = {
  Code,
  ColorPicker,
  ConfirmDeleteModal,
  ConfirmModal,
  DeleteModal,
  DropdownItem,
  DropdownMenu,
  FeatureToggle,
  Input,
  PhoneInput,
  Label,
  LoadingState,
  Modal,
  ModalHeader,
  Spinner,
  Tabs,
  TabsItem,
  DatePicker,
  install(Vue) {
    const keys = Object.keys(this);
    keys.pop(); // remove 'install' from keys
    let i = keys.length;
    while (i--) {
      Vue.component(`woot${keys[i]}`, this[keys[i]]);
    }
  },
};

if (typeof window !== 'undefined' && window.Vue) {
  window.Vue.use(WootUIKit);
}

export default WootUIKit;
