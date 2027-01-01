<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import {
  computed,
  defineAsyncComponent,
  nextTick,
  onBeforeUnmount,
  reactive,
  ref,
  watch,
} from 'vue';
import { useAlert } from 'dashboard/composables';
import { useMapGetter, useStore } from 'dashboard/composables/store';
import ConversationAiAPI from 'dashboard/api/captain/conversationAi';
import RottaHubAPI from 'dashboard/api/rottaHub';
import GalleryView from 'dashboard/components/widgets/conversation/components/GalleryView.vue';
import { sameOriginStorageUrl } from 'dashboard/helper/URLHelper';
import GoogleMapsButton from 'dashboard/components-next/RottaMap/GoogleMapsButton.vue';
import PaymentCard from 'dashboard/components-next/RottaPayments/PaymentCard.vue';
import { may } from 'dashboard/helper/rottaTeam';
import ProfileTotal from 'dashboard/components-next/RottaPayments/ProfileTotal.vue';
import QuoteTimeline from 'dashboard/components-next/RottaQuotes/QuoteTimeline.vue';
import ServiceConfirm from 'dashboard/components-next/RottaServices/ServiceConfirm.vue';
import { hasServices } from 'dashboard/helper/rottaServices';
import DriverOfferWindow from 'dashboard/components-next/RottaDriverOffer/DriverOfferWindow.vue';
import { runPaymentJob } from 'dashboard/composables/usePaymentActions';
import { parseMoney } from 'dashboard/helper/driverGroup';
import { cubageView, lowPriceAlert } from 'dashboard/helper/rottaCubage';
import { bestAddress } from 'dashboard/helper/rottaRouteMap';
import MessageApi from 'dashboard/api/inbox/message';
import {
  PROFILE_KEY,
  changedProfileFields,
  profileUpdate,
} from 'dashboard/helper/rottaProfileDraft';
import {
  keepProfileDraft,
  takeProfileDraft,
  setProfileEditing,
} from 'dashboard/composables/useProfileDrafts';
import { splitPickupName } from 'dashboard/helper/rottaPickup';
import { profileFreights } from 'dashboard/helper/rottaHubTrail';
import {
  currentPaymentFreight,
  paymentView,
} from 'dashboard/helper/rottaPayments';
import {
  assemblyPieces,
  assemblyVerdict,
  photoRequestText,
} from 'dashboard/helper/rottaAssembly';

const props = defineProps({
  contact: {
    type: Object,
    default: () => ({}),
  },
  conversationId: {
    type: [Number, String],
    default: undefined,
  },
  // The invented client of the tour: { quote, check }. Nothing is asked to the
  // server nor saved.
  demo: {
    type: Object,
    default: null,
  },
});

// Downloaded only when someone opens the simulation.
const SimulatorWindow = defineAsyncComponent(
  () => import('dashboard/components-next/RottaSimulator/SimulatorWindow.vue')
);

// Google Maps shortcut: the fullest address typed (street, else city), so
// the route opens already filled with the client's origin and destination.
const mapOrigin = computed(() =>
  // eslint-disable-next-line no-use-before-define
  bestAddress(form.origin_address, form.origin)
);
const mapDestination = computed(() =>
  // eslint-disable-next-line no-use-before-define
  bestAddress(form.destination_address, form.destination)
);

// The window of the freight for the driver, opened by the left column.
// It is the time of the last click, so clicking again brings it back.
const driverOpen = defineModel('driverOpen', { type: Number, default: 0 });

// The items inside the truck, in 3D. Same rule: the time of the last click.
const simulatorOpen = ref(0);

const store = useStore();
const paymentSchedule = computed(
  () =>
    store.getters.getConversationById?.(props.conversationId)?.rotta_pickup ||
    null
);
const isClosed = computed(() =>
  (
    store.getters.getConversationById?.(props.conversationId)?.labels || []
  ).some(label => ['clientes-fechados', 'finalizados'].includes(label))
);
// What the client signed. An old move already paid says nothing about the
// quotes of a new one.
const signedTotal = computed(() => {
  const view = paymentView(
    props.contact,
    currentPaymentFreight(profileFreights(props.contact))
  );
  if (!view || (!view.next && !isClosed.value)) return null;
  return view.stages.reduce((sum, stage) => sum + stage.amount, 0) || null;
});
const isSaving = ref(false);
const isFillingWithAi = ref(false);
const isDirty = ref(false);

const createEmptyProfile = () => ({
  origin: '',
  destination: '',
  origin_address: '',
  destination_address: '',
  move_date: '',
  collection_window: '',
  budget_value: '',
  driver_value: '',
  driver_value_helpers: '',
  items: '',
  observations: '',
  helpers_origin: 0,
  helpers_destination: 0,
  assembly_items: '',
  disassembly_items: '',
});

const form = reactive(createEmptyProfile());

// 18/12 (Nayane): montagem pedida sem dizer quais móveis, ou pedida depois do orçamento, fica em amarelo.
const assemblyPending = value =>
  /a definir|ainda n[ãa]o or[çc]ad|pendente|a confirmar/i.test(
    String(value || '')
  );

const clampHelpers = value => {
  const parsed = Number.parseInt(value, 10);
  if (!Number.isFinite(parsed)) return 0;
  return Math.min(99, Math.max(0, parsed));
};

const savedProfile = computed(() => {
  const attributes = props.contact?.custom_attributes || {};
  return attributes[PROFILE_KEY] || attributes.rottaMoveProfile || {};
});

const additionalAttributes = computed(
  () => props.contact?.additional_attributes || {}
);

const whatsappLastSeen = computed(() => {
  const attributes = additionalAttributes.value;
  return (
    attributes.rotta_uazapi_last_seen_at ||
    attributes.rotta_uazapi_last_seen ||
    ''
  );
});

const formatDate = value => {
  if (!value) return 'Não informado';

  const raw = String(value).trim();
  const numeric = /^\d+(\.\d+)?$/.test(raw) ? Number(raw) : Number.NaN;
  const date = Number.isFinite(numeric)
    ? new Date(numeric > 1_000_000_000_000 ? numeric : numeric * 1000)
    : new Date(raw);

  if (Number.isNaN(date.getTime())) return 'Não informado';

  return new Intl.DateTimeFormat('pt-BR', {
    timeZone: 'America/Sao_Paulo',
    dateStyle: 'short',
    timeStyle: 'short',
    hour12: false,
  }).format(date);
};

const markDirty = () => {
  isDirty.value = true;
};

// From the timeline of quotes: only fills the field, saving is the next click.
const useQuoteAmount = amount => {
  form.budget_value = amount;
  markDirty();
  useAlert('Valor no perfil. Clique em “Salvar perfil” para valer.');
};

const textOf = field => String(form[field] ?? '').trim();
const normalisedProfile = () => ({
  origin: textOf('origin'),
  destination: textOf('destination'),
  origin_address: textOf('origin_address'),
  destination_address: textOf('destination_address'),
  move_date: textOf('move_date'),
  collection_window: textOf('collection_window'),
  budget_value: textOf('budget_value'),
  driver_value: textOf('driver_value'),
  driver_value_helpers: textOf('driver_value_helpers'),
  items: textOf('items'),
  observations: textOf('observations'),
  helpers_origin: clampHelpers(form.helpers_origin),
  helpers_destination: clampHelpers(form.helpers_destination),
  assembly_items: textOf('assembly_items'),
  disassembly_items: textOf('disassembly_items'),
});

// The profile on screen: the client it belongs to and how it was before the
// person typed, to know which fields they changed.
let loaded = { contactId: null, moveId: '', name: '', profile: {} };
const currentMove = () =>
  props.contact?.custom_attributes?.rotta_moves?.current?.freight_id || '';
let sending = null;
const changedFields = () =>
  changedProfileFields(loaded.profile, normalisedProfile());
const contactName = () =>
  splitPickupName(
    props.contact?.name,
    props.contact?.custom_attributes?.rotta_pickup_name_suffix,
    true
  )[0].trim();
// Leaving with something typed and not saved: ask before throwing it away.
const keepUnsaved = () => {
  if (!isDirty.value || !loaded.contactId) return;
  // What is already on its way to the server is not asked again.
  const changed = sending
    ? changedProfileFields(sending, normalisedProfile())
    : changedFields();
  if (Object.keys(changed).length)
    keepProfileDraft({
      contactId: loaded.contactId,
      name: loaded.name,
      changed,
    });
  isDirty.value = false;
};

const loadProfile = () => {
  const contactId = props.contact?.id || null;
  const sameContact = loaded.contactId === contactId;
  const moveId = currentMove();
  // Another transport of the same client began (or was undone): what was typed
  // belongs to the one before and must not land on this one.
  if (sameContact && isDirty.value && loaded.moveId !== moveId) {
    isDirty.value = false;
    useAlert(
      'Este cliente mudou de transporte. O que não foi salvo era do anterior e ficou de fora.'
    );
  }
  // Same client with unsaved edits: what the person typed stays and the other
  // fields follow what the AI or the WhatsApp group has just written.
  const draft =
    sameContact && isDirty.value
      ? changedFields()
      : takeProfileDraft(contactId)?.changed;
  if (!sameContact) keepUnsaved();

  const profile = savedProfile.value || {};
  Object.assign(form, createEmptyProfile(), profile, {
    helpers_origin: clampHelpers(profile.helpers_origin),
    helpers_destination: clampHelpers(profile.helpers_destination),
  });
  loaded = {
    contactId,
    moveId,
    name: contactName(),
    profile: normalisedProfile(),
  };
  if (draft) Object.assign(form, draft);
  isDirty.value = Boolean(draft && Object.keys(changedFields()).length);
};

watch(() => [props.contact?.id, savedProfile.value], loadProfile, {
  immediate: true,
  deep: true,
});
watch(
  [isDirty, () => props.contact?.id],
  ([dirty, id], [, before] = []) => {
    if (before && before !== id) setProfileEditing(before, false);
    setProfileEditing(id, dirty);
  },
  { immediate: true }
);
onBeforeUnmount(() => {
  keepUnsaved();
  setProfileEditing(props.contact?.id, false);
});

const save = async () => {
  if (!props.contact?.id || isSaving.value || !isDirty.value) return;

  const contactId = props.contact.id;
  const { name } = loaded;
  const changed = changedFields();
  if (!Object.keys(changed).length) {
    isDirty.value = false;
    return;
  }
  const sent = normalisedProfile();
  sending = sent;
  isSaving.value = true;
  try {
    await store.dispatch('contacts/update', {
      id: contactId,
      customAttributes: profileUpdate(savedProfile.value, changed),
    });
    // Another client may be on screen by now, with edits of their own; and what
    // was typed while it was saving is still to be saved.
    if (loaded.contactId === contactId)
      isDirty.value =
        Object.keys(changedProfileFields(sent, normalisedProfile())).length > 0;
    useAlert('Perfil da mudança salvo.');
  } catch (error) {
    useAlert(error.message || 'Não foi possível salvar o perfil da mudança.');
    // The person left while it was saving: ask, instead of losing the edits.
    if (loaded.contactId !== contactId)
      keepProfileDraft({ contactId, name, changed });
  } finally {
    sending = null;
    isSaving.value = false;
  }
};

// "Voltar para R$ 4.000,00": the profile says again what the Financeiro has.
const restoreAmount = amount => {
  form.budget_value = amount;
  markDirty();
  save();
};

// The new total is already in the profile: nothing left to save in this field.
const keepNewTotal = async amount => {
  form.budget_value = amount;
  await nextTick();
  isDirty.value = Object.keys(changedFields()).length > 0;
};

const fillWithAi = async () => {
  if (!props.contact?.id || !props.conversationId || isFillingWithAi.value)
    return;
  if (isDirty.value) {
    useAlert('Salve as alterações manuais antes de usar a IA.');
    return;
  }

  const contactId = props.contact.id;
  const conversationId = props.conversationId;
  isFillingWithAi.value = true;
  try {
    const response = await ConversationAiAPI.profile(conversationId);
    const payload = response.data || {};
    if (
      props.contact?.id !== contactId ||
      props.conversationId !== conversationId
    )
      return;
    if (payload.profile && !isDirty.value) {
      Object.assign(form, createEmptyProfile(), payload.profile);
    }
    if (payload.contact && payload.profile) {
      const latestContact = store.getters['contacts/getContact'](contactId);
      await store.dispatch('contacts/updateContact', {
        ...props.contact,
        ...latestContact,
        ...payload.contact,
        custom_attributes: {
          ...(latestContact?.custom_attributes ||
            props.contact.custom_attributes),
          [PROFILE_KEY]: payload.profile,
        },
      });
    }
    if (payload.partial) {
      useAlert(
        'Confira os dados recuperados e os campos que ficaram em branco.'
      );
    } else {
      useAlert(
        payload.changed_fields?.length || payload.contact_name_changed
          ? 'Perfil preenchido e salvo pela IA.'
          : 'Nenhuma informação nova com evidência foi encontrada.'
      );
    }
  } catch (error) {
    useAlert(
      error.response?.data?.error ||
        'Não foi possível preencher o perfil com IA. Tente novamente ou preencha os campos manualmente.'
    );
  } finally {
    isFillingWithAi.value = false;
  }
};

// ---------- 18/12 (Kelvin): perfil visual ----------
const fold = text =>
  String(text || '')
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, ' ')
    .trim();

const formatMoney = value =>
  new Intl.NumberFormat('pt-BR', { style: 'currency', currency: 'BRL' }).format(
    value
  );
const margin = computed(() => {
  const freight = parseMoney(form.budget_value);
  const driver = parseMoney(form.driver_value);
  if (!freight || !driver) return null;
  return {
    value: freight - driver,
    percent: ((freight - driver) / freight) * 100,
  };
});

// Cubagem e veiculo do ultimo orcamento da calculadora.
const quote = ref(null);
const quoteState = ref('idle');
// "Recalcular": the list measured again, apart from the calculator.
const cubageCheck = ref(null);
const isMeasuring = ref(false);
const loadQuote = async () => {
  if (props.demo) {
    quote.value = props.demo.quote;
    quoteState.value = 'ready';
    return;
  }
  const id = props.contact?.id;
  if (!id) return;
  quoteState.value = 'loading';
  cubageCheck.value = null;
  try {
    const { data } = await RottaHubAPI.quoteCubage(id);
    if (props.contact?.id !== id) return;
    quote.value = data?.found ? data : null;
    cubageCheck.value = data?.check || null;
    quoteState.value = 'ready';
  } catch (error) {
    if (props.contact?.id === id) quoteState.value = 'error';
  }
};
watch(() => props.contact?.id, loadQuote, { immediate: true });
// The window belongs to the client on screen.
watch(
  () => props.contact?.id,
  () => {
    driverOpen.value = 0;
    simulatorOpen.value = 0;
  }
);
const formatM3 = value =>
  `${Number(value || 0).toLocaleString('pt-BR', { maximumFractionDigits: 2 })} m³`;
const quoteDate = computed(() => {
  const at = quote.value?.updated_at;
  if (!at) return '';
  const date = new Date(at);
  return Number.isNaN(date.getTime())
    ? ''
    : new Intl.DateTimeFormat('pt-BR', {
        day: '2-digit',
        month: '2-digit',
      }).format(date);
});
const cubage = computed(() =>
  cubageView({
    quote: quote.value,
    check: cubageCheck.value,
    items: form.items,
  })
);
// The recalculated cubage falls in a dearer bracket than the one charged.
const lowPrice = computed(() =>
  lowPriceAlert({
    view: cubage.value,
    quote: quote.value,
    charged: signedTotal.value || parseMoney(form.budget_value),
  })
);
const itemCubage = computed(() =>
  [...(cubage.value?.rows || [])].sort((a, b) => Number(b.m3) - Number(a.m3))
);
const rowNote = row => {
  if (row.source === 'raised')
    return `medida ajustada, a tabela dava ${formatM3(row.table_m3)}`;
  if (row.source === 'ai') return 'medida da IA';
  return row.estimated || row.doubt ? 'estimado' : '';
};
// Where the number on the tile comes from, in one line.
const cubageNote = computed(() => {
  if (isMeasuring.value) return 'Medindo item por item…';
  const { fromCheck, calculated, measured, outdated } = cubage.value || {};
  if (fromCheck)
    return calculated
      ? `Recalculada. Na calculadora era ${formatM3(calculated)}`
      : 'Recalculada pela lista de itens';
  if (measured)
    return measured === calculated
      ? 'Conferida: deu o mesmo valor'
      : `Conferida: a lista dá ${formatM3(measured)}. Fica o maior`;
  return outdated ? 'A lista mudou depois da conferência' : '';
});
const recalculateCubage = async () => {
  if (props.demo) {
    isMeasuring.value = true;
    setTimeout(() => {
      cubageCheck.value = props.demo.check;
      isMeasuring.value = false;
    }, 900);
    return;
  }
  const id = props.contact?.id;
  if (!id || isMeasuring.value) return;
  if (!textOf('items')) {
    useAlert('Preencha a lista de itens antes de recalcular a cubagem.');
    return;
  }
  const before = cubage.value?.m3 || 0;
  isMeasuring.value = true;
  try {
    const result = await runPaymentJob(
      () => RottaHubAPI.recalculateCubage(id, textOf('items')),
      () => props.contact?.id === id
    );
    if (!result) return;
    cubageCheck.value = result;
    if (!before) useAlert(`Cubagem calculada: ${formatM3(result.m3)}.`);
    else
      useAlert(
        result.m3 > before
          ? `A cubagem subiu de ${formatM3(before)} para ${formatM3(result.m3)}. O preço não muda sozinho.`
          : `Cubagem conferida. Continua ${formatM3(before)}.`
      );
  } catch (error) {
    useAlert(
      error.response?.data?.error ||
        (error.isJob && error.message) ||
        'Não foi possível recalcular a cubagem agora. Tente de novo.'
    );
  } finally {
    isMeasuring.value = false;
  }
};

// Montagem e desmontagem: Sim / Nao, um movel por linha, fotos do chat por movel.
const assemblyMode = field => assemblyVerdict(form[field]).mode;
const assemblyReason = field => assemblyVerdict(form[field]).reason;

// Ajudantes, montagem e desmontagem: cada clique abre a pergunta, e o sim já
// grava no perfil (e no contrato que ainda não saiu).
const serviceAsk = ref(null);
const saveServices = async patch => {
  serviceAsk.value = null;
  const fields = Object.keys(patch);
  const before = Object.fromEntries(fields.map(key => [key, form[key]]));
  Object.assign(form, patch);
  if (props.demo || !props.contact?.id) return;
  const contactId = props.contact.id;
  isSaving.value = true;
  try {
    // Só estes campos: o que estiver digitado e não salvo continua esperando.
    await store.dispatch('contacts/update', {
      id: contactId,
      customAttributes: profileUpdate(savedProfile.value, patch),
    });
    useAlert('Serviços atualizados no perfil.');
  } catch (error) {
    if (loaded.contactId === contactId) Object.assign(form, before);
    useAlert('Não foi possível salvar os serviços agora. Tente de novo.');
  } finally {
    isSaving.value = false;
  }
};
const askNone = field => {
  if (assemblyMode(field) !== 'no')
    serviceAsk.value = { kind: 'none', key: field };
};
const askPiece = field => {
  serviceAsk.value = { kind: 'add', key: field };
};

const assemblyLines = field =>
  assemblyPieces(form[field])
    .map(piece => piece.line)
    .map(line => {
      const quantity = line.match(/^\[(\d+)\]\s*/);
      const rest = quantity ? line.slice(quantity[0].length) : line;
      const note = rest.match(/\s*\(([^)]*)\)\s*$/);
      const name = note ? rest.slice(0, note.index).trim() : rest;
      return {
        line,
        name,
        quantity: quantity ? Number(quantity[1]) : 1,
        note: note ? note[1] : '',
        pending: assemblyPending(line),
      };
    });

const chatAttachments = useMapGetter('getSelectedChatAttachments');
const photoLinks = computed(() => {
  const stored = props.contact?.custom_attributes?.rotta_assembly_photos;
  return stored && typeof stored.links === 'object' ? stored.links : {};
});
// "Torre (módulo cozinha)" e "Torre" são o mesmo móvel: compara sem os parênteses.
const furnitureKey = name => fold(String(name || '').replace(/\s*\(.*$/, ''));
const photosFor = name => {
  const key = furnitureKey(name);
  const ids = Object.entries(photoLinks.value)
    .filter(([, link]) => furnitureKey(link?.item) === key)
    .map(([id]) => Number(id));
  if (!ids.length) return [];
  return (chatAttachments.value || []).filter(
    attachment =>
      ids.includes(Number(attachment.id)) && attachment.file_type === 'image'
  );
};
// "Pedir foto": mensagem pronta para o cliente, só sai depois de confirmar.
const photoAsk = ref(null);
const photoSending = ref(false);
const askPhoto = (field, piece) => {
  if (!props.conversationId) return;
  photoAsk.value = {
    key: `${field}:${piece.line}`,
    piece: piece.name,
    text: photoRequestText({
      clientName: props.contact?.name,
      piece: piece.name,
      kind: field === 'disassembly_items' ? 'disassembly' : 'assembly',
    }),
  };
};
const sendPhotoAsk = async () => {
  const ask = photoAsk.value;
  const message = String(ask?.text || '').trim();
  if (!ask || !message || photoSending.value || !props.conversationId) return;
  photoSending.value = true;
  try {
    await MessageApi.create({ conversationId: props.conversationId, message });
    photoAsk.value = null;
    useAlert(`Pedido de foto enviado ao cliente: ${ask.piece}.`);
  } catch (error) {
    useAlert('Não foi possível enviar o pedido de foto. Tente de novo.');
  } finally {
    photoSending.value = false;
  }
};

const photoUrl = attachment =>
  sameOriginStorageUrl(attachment.thumb_url || attachment.data_url);
const galleryAttachment = ref(null);
const galleryAll = ref([]);
const openPhoto = (attachment, all) => {
  galleryAll.value = all;
  galleryAttachment.value = attachment;
};

// Observacoes em grupos coloridos.
const NOTE_GROUPS = [
  {
    key: 'Pagamento',
    tone: 'green',
    icon: 'i-lucide-wallet',
    test: /pag|sinal|pix|parcel|entrada|\d+\s*%|cart[aã]o|boleto|dep[oó]sito/i,
  },
  {
    key: 'Acesso',
    tone: 'orange',
    icon: 'i-lucide-door-open',
    test: /escada|elevador|andar|pr[eé]dio|estreit|port[aã]o|acesso|estacion|condom|garagem|rampa/i,
  },
  {
    key: 'Ajudantes',
    tone: 'blue',
    icon: 'i-lucide-users',
    test: /ajudante|irm[aã]o|cliente carrega|por conta do cliente/i,
  },
  {
    key: 'Itens especiais',
    tone: 'purple',
    icon: 'i-lucide-package-open',
    test: /moto|piano|fr[aá]gil|vidro|carro|ve[ií]culo|pet|animal|planta|aqu[aá]rio|cofre|item especial|taxa/i,
  },
  {
    key: 'Datas',
    tone: 'teal',
    icon: 'i-lucide-calendar-days',
    test: /\bdata\b|\bdia \d|prazo|janela|semana|hor[aá]rio|manh[aã]|tarde/i,
  },
  {
    key: 'Referência',
    tone: 'clay',
    icon: 'i-lucide-map-pin',
    test: /refer[eê]ncia|muro|ao lado|em frente|perto d|cor (azul|branc|verde|amarel)/i,
  },
  {
    key: 'Contato',
    tone: 'indigo',
    icon: 'i-lucide-phone',
    test: /telefone|whats|contato|ligar|e-mail|recebe a mudan|respons[aá]vel/i,
  },
];
const OTHER_GROUP = {
  key: 'Outros',
  tone: 'gray',
  icon: 'i-lucide-sticky-note',
};
const editingNotes = ref(false);
const noteGroups = computed(() => {
  const text = String(form.observations || '').trim();
  if (!text) return [];
  const pieces = text
    .split(/\n+/)
    .flatMap(line => line.split(/(?<=[.;!])\s+(?=[A-ZÁÉÍÓÚÂÊÔÃÕÇ])/))
    .map(piece => piece.replace(/^[\s•*-]+/, '').trim())
    .filter(Boolean);
  const groups = new Map();
  pieces.forEach(piece => {
    const labelled = piece.match(/^([A-Za-zÀ-ÿ ]{3,24}):\s*(.+)$/);
    const label = labelled ? fold(labelled[1]) : '';
    let group = labelled
      ? [...NOTE_GROUPS, OTHER_GROUP].find(g => label.startsWith(fold(g.key)))
      : null;
    const body = group && label === fold(group.key) ? labelled[2] : piece;
    group = group || NOTE_GROUPS.find(g => g.test.test(body)) || OTHER_GROUP;
    if (!groups.has(group.key)) groups.set(group.key, { ...group, lines: [] });
    groups.get(group.key).lines.push(body.replace(/[.;]\s*$/, ''));
  });
  const order = [...NOTE_GROUPS, OTHER_GROUP].map(g => g.key);
  return [...groups.values()].sort(
    (a, b) => order.indexOf(a.key) - order.indexOf(b.key)
  );
});
</script>

<template>
  <section
    class="rotta-contact-profile"
    aria-labelledby="rotta-contact-profile-title"
  >
    <div class="rotta-contact-profile__header">
      <div>
        <h3 id="rotta-contact-profile-title">Perfil da mudança</h3>
        <p>
          A IA atualiza a cada mensagem nova. O que você digita aqui fica até
          chegar uma mensagem mais nova sobre aquilo.
        </p>
      </div>
      <button
        type="button"
        class="rotta-contact-profile__ai"
        aria-label="Preencher perfil da mudança com IA"
        title="Ler a conversa e preencher o perfil com IA"
        :disabled="isFillingWithAi || !contact.id || !conversationId"
        :aria-busy="isFillingWithAi"
        @click="fillWithAi"
      >
        <span class="i-lucide-sparkles size-4" aria-hidden="true" />
        <span>{{
          isFillingWithAi ? 'Lendo conversa…' : 'Preencher com IA'
        }}</span>
      </button>
    </div>

    <form
      class="rotta-contact-profile__form"
      @submit.prevent="save"
      @input="markDirty"
    >
      <!-- Valores e cubagem: o que se olha primeiro -->
      <div class="rp-hero">
        <label class="rp-tile rp-tile--freight">
          <span class="rp-tile__label">
            <span class="i-lucide-truck size-3.5" aria-hidden="true" />
            Valor do transporte
          </span>
          <input
            v-model="form.budget_value"
            class="rp-tile__money"
            type="text"
            inputmode="decimal"
            placeholder="R$ 0,00"
          />
          <small v-if="margin" class="rp-tile__foot">
            Fica para a Rotta {{ formatMoney(margin.value) }} ·
            {{ Math.round(margin.percent) }}%
          </small>
          <small v-else class="rp-tile__foot">
            Último valor enviado ao cliente
          </small>
        </label>
        <label class="rp-tile rp-tile--driver">
          <span class="rp-tile__label">
            <span class="i-lucide-handshake size-3.5" aria-hidden="true" />
            Valor do motorista
          </span>
          <input
            v-model="form.driver_value"
            class="rp-tile__money rp-tile__money--small"
            type="text"
            inputmode="decimal"
            placeholder="R$ 0,00"
            title="Valor fechado com o motorista. Vai para a ordem de serviço, o Financeiro e o nome do grupo. O cliente nunca vê."
          />
          <small class="rp-tile__foot"> O cliente nunca vê </small>
        </label>
        <div class="rp-tile rp-tile--cube">
          <span class="rp-tile__label">
            <span class="i-lucide-box size-3.5" aria-hidden="true" />
            Cubagem
          </span>
          <template v-if="cubage">
            <strong class="rp-tile__cube">{{ formatM3(cubage.m3) }}</strong>
            <small class="rp-tile__foot">
              <span>{{ cubage.vehicle || 'Veículo a definir' }}</span>
              <span v-if="quoteDate && !cubage.fromCheck" :title="quote.code">
                Orçamento de {{ quoteDate }}
              </span>
            </small>
          </template>
          <template v-else>
            <strong class="rp-tile__cube is-empty">—</strong>
            <small class="rp-tile__foot">
              {{
                quoteState === 'loading'
                  ? 'Buscando na calculadora…'
                  : quoteState === 'error'
                    ? 'Calculadora fora do ar agora'
                    : 'Sem orçamento da calculadora'
              }}
            </small>
          </template>
          <small
            v-if="cubageNote"
            class="rp-tile__foot rp-tile__note"
            role="status"
          >
            {{ cubageNote }}
          </small>
          <button
            type="button"
            class="rp-tile__again"
            title="Mede de novo cada item da lista. O preço não muda."
            :disabled="isMeasuring"
            :aria-busy="isMeasuring"
            @click="recalculateCubage"
          >
            <span
              class="i-lucide-refresh-cw size-3.5"
              :class="{
                'animate-spin motion-reduce:animate-none': isMeasuring,
              }"
              aria-hidden="true"
            />
            {{ isMeasuring ? 'Recalculando…' : 'Recalcular' }}
          </button>
        </div>
      </div>

      <!-- Valor diferente do Financeiro: pergunta antes de mudar o total -->
      <ProfileTotal
        :contact="contact"
        :amount="String(form.budget_value || '')"
        @restore="restoreAmount"
        @saved="keepNewTotal"
      />

      <div v-if="lowPrice" class="rotta-fin rp-lowprice" role="status">
        <span class="i-lucide-triangle-alert size-4" aria-hidden="true" />
        <div>
          <strong>O preço pode ter ficado baixo</strong>
          <p>
            A cubagem passou para {{ formatM3(cubage.m3) }} e mudou de faixa na
            tabela.
            <template v-if="lowPrice.extra">
              Pela conta da calculadora, o transporte ficaria cerca de
              <b>{{ formatMoney(lowPrice.extra) }}</b> mais caro.
            </template>
            {{
              signedTotal
                ? 'O contrato já está assinado: leve isso em conta no valor do motorista.'
                : 'O valor do cliente não mudou. Confira antes de fechar.'
            }}
          </p>
        </div>
      </div>

      <!-- Todos os orçamentos enviados e o que mudou de um para o outro -->
      <QuoteTimeline
        v-if="!demo"
        :contact-id="contact?.id"
        :conversation-id="conversationId"
        :amount="form.budget_value"
        :contract="signedTotal"
        :closed="isClosed"
        :client="contactName()"
        :origin="form.origin"
        :destination="form.destination"
        @use="useQuoteAmount"
      />

      <!-- Financeiro: só depois do contrato assinado; abre a janela completa -->
      <PaymentCard
        v-if="may('payments')"
        :contact="contact"
        :conversation-id="conversationId"
        :schedule="paymentSchedule"
      />

      <!-- Rota: cidade, endereço completo e mapa na mesma linha -->
      <section class="rp-card" aria-labelledby="rp-route-title">
        <header class="rp-card__head">
          <h4 id="rp-route-title">Rota</h4>
          <GoogleMapsButton
            :origin="mapOrigin"
            :destination="mapDestination"
            :title="contact.name"
            label="Ver rota"
          />
        </header>
        <div class="rp-stop rp-stop--origin">
          <span class="rp-stop__dot" aria-hidden="true" />
          <span class="rp-stop__label">Coleta</span>
          <input
            v-model="form.origin"
            class="rp-stop__city"
            type="text"
            aria-label="Coleta: cidade"
            placeholder="Cidade/UF"
            autocomplete="address-level2"
          />
          <input
            id="rotta-origin-address"
            v-model="form.origin_address"
            class="rp-stop__address"
            type="text"
            aria-label="Endereço completo de coleta"
            placeholder="Rua, número, bairro, cidade/UF"
            autocomplete="off"
          />
          <GoogleMapsButton
            variant="icon"
            :origin="mapOrigin"
            :title="`Coleta · ${contact.name || ''}`"
          />
        </div>
        <div class="rp-stop rp-stop--destination">
          <span class="rp-stop__dot" aria-hidden="true" />
          <span class="rp-stop__label">Entrega</span>
          <input
            v-model="form.destination"
            class="rp-stop__city"
            type="text"
            aria-label="Entrega: cidade"
            placeholder="Cidade/UF"
            autocomplete="address-level2"
          />
          <input
            id="rotta-destination-address"
            v-model="form.destination_address"
            class="rp-stop__address"
            type="text"
            aria-label="Endereço completo de entrega"
            placeholder="Rua, número, bairro, cidade/UF"
            autocomplete="off"
          />
          <GoogleMapsButton
            variant="icon"
            :destination="mapDestination"
            :title="`Entrega · ${contact.name || ''}`"
          />
        </div>
        <div class="rotta-contact-profile__grid">
          <label class="rotta-contact-profile__field">
            <span>Data da mudança</span>
            <input
              v-model="form.move_date"
              type="text"
              placeholder="Ex.: 25/10/2026"
            />
          </label>
          <label class="rotta-contact-profile__field">
            <span>Janela de coleta</span>
            <input
              v-model="form.collection_window"
              type="text"
              placeholder="Ex.: entre 27 e 31/12"
              autocomplete="off"
            />
          </label>
        </div>
      </section>

      <!-- Itens e cubagem por item -->
      <section class="rp-card" aria-labelledby="rp-items-title">
        <header class="rp-card__head">
          <h4 id="rp-items-title">Lista de itens</h4>
          <span class="rp-card__side">
            <button
              type="button"
              class="rp-simulate"
              :disabled="!textOf('items')"
              :title="
                textOf('items')
                  ? 'Ver os itens dentro do caminhão'
                  : 'Preencha a lista de itens para simular'
              "
              @click="simulatorOpen = Date.now()"
            >
              <span class="i-lucide-truck size-3.5" aria-hidden="true" />
              Simulação
            </button>
            <span v-if="cubage" class="rp-chip">
              {{ formatM3(cubage.m3) }} no total
            </span>
          </span>
        </header>
        <label class="rotta-contact-profile__field">
          <textarea
            v-model="form.items"
            rows="4"
            aria-label="Lista de itens"
            placeholder="Móveis, caixas e demais itens da mudança"
          />
        </label>
        <details v-if="itemCubage.length" class="rp-cube">
          <summary>
            <span class="i-lucide-ruler size-3.5" aria-hidden="true" />
            Cubagem por item ({{ itemCubage.length }})
          </summary>
          <ul>
            <li v-for="row in itemCubage" :key="row.name">
              <span class="rp-cube__qty">{{ row.quantity }}×</span>
              <span class="rp-cube__name">
                {{ row.name }}
                <em v-if="rowNote(row)">{{ rowNote(row) }}</em>
              </span>
              <span class="rp-cube__m3">{{ formatM3(row.m3) }}</span>
            </li>
          </ul>
        </details>
        <p v-else-if="quote && quote.cubage" class="rp-hint">
          A cubagem de cada item aparece a partir do próximo orçamento da
          calculadora.
        </p>
      </section>

      <!-- Serviços -->
      <section class="rp-card" aria-labelledby="rotta-contact-services-title">
        <header class="rp-card__head">
          <h4 id="rotta-contact-services-title">Serviços</h4>
        </header>
        <div class="rp-helpers">
          <div class="rp-helper">
            <span>Ajudantes na origem</span>
            <div class="rotta-contact-profile__stepper">
              <button
                type="button"
                aria-label="Diminuir ajudantes na origem"
                :disabled="form.helpers_origin === 0"
                @click="
                  serviceAsk = {
                    kind: 'count',
                    key: 'helpers_origin',
                    count: form.helpers_origin - 1,
                  }
                "
              >
                <span class="i-lucide-minus size-4" aria-hidden="true" />
              </button>
              <output aria-live="polite">{{ form.helpers_origin }}</output>
              <button
                type="button"
                aria-label="Aumentar ajudantes na origem"
                @click="
                  serviceAsk = {
                    kind: 'count',
                    key: 'helpers_origin',
                    count: form.helpers_origin + 1,
                  }
                "
              >
                <span class="i-lucide-plus size-4" aria-hidden="true" />
              </button>
            </div>
          </div>
          <div class="rp-helper">
            <span>Ajudantes no destino</span>
            <div class="rotta-contact-profile__stepper">
              <button
                type="button"
                aria-label="Diminuir ajudantes no destino"
                :disabled="form.helpers_destination === 0"
                @click="
                  serviceAsk = {
                    kind: 'count',
                    key: 'helpers_destination',
                    count: form.helpers_destination - 1,
                  }
                "
              >
                <span class="i-lucide-minus size-4" aria-hidden="true" />
              </button>
              <output aria-live="polite">{{ form.helpers_destination }}</output>
              <button
                type="button"
                aria-label="Aumentar ajudantes no destino"
                @click="
                  serviceAsk = {
                    kind: 'count',
                    key: 'helpers_destination',
                    count: form.helpers_destination + 1,
                  }
                "
              >
                <span class="i-lucide-plus size-4" aria-hidden="true" />
              </button>
            </div>
          </div>
        </div>

        <div
          v-for="block in [
            {
              field: 'disassembly_items',
              title: 'Desmontar na origem',
              icon: 'i-lucide-hammer',
            },
            {
              field: 'assembly_items',
              title: 'Montar no destino',
              icon: 'i-lucide-wrench',
            },
          ]"
          :key="block.field"
          class="rp-asm"
          :class="{ 'is-pending': assemblyPending(form[block.field]) }"
        >
          <div class="rp-asm__head">
            <span class="rp-asm__title">
              <span :class="block.icon" class="size-4" aria-hidden="true" />
              {{ block.title }}
            </span>
            <div class="rp-seg" role="radiogroup" :aria-label="block.title">
              <button
                type="button"
                role="radio"
                :aria-checked="assemblyMode(block.field) === 'yes'"
                :class="{ 'is-on': assemblyMode(block.field) === 'yes' }"
                @click="
                  assemblyMode(block.field) !== 'yes' && askPiece(block.field)
                "
              >
                Sim
              </button>
              <button
                type="button"
                role="radio"
                :aria-checked="assemblyMode(block.field) === 'no'"
                :class="{ 'is-on is-no': assemblyMode(block.field) === 'no' }"
                @click="askNone(block.field)"
              >
                Não
              </button>
            </div>
          </div>
          <template v-if="assemblyMode(block.field) === 'yes'">
            <ul v-if="assemblyLines(block.field).length" class="rp-asm__list">
              <li
                v-for="(piece, index) in assemblyLines(block.field)"
                :key="piece.line"
                :class="{ 'is-pending': piece.pending }"
              >
                <div class="rp-asm__item">
                  <span class="rp-asm__name">
                    <b v-if="piece.quantity > 1">{{ piece.quantity }}×</b>
                    {{ piece.name }}
                  </span>
                  <span v-if="piece.note" class="rp-asm__note">{{
                    piece.note
                  }}</span>
                </div>
                <span class="rp-asm__change">
                  <button
                    type="button"
                    :aria-label="`Mudar ${piece.name}`"
                    title="Mudar nome ou quantidade"
                    @click="
                      serviceAsk = { kind: 'edit', key: block.field, index }
                    "
                  >
                    <span class="i-lucide-pencil size-3.5" aria-hidden="true" />
                  </button>
                  <button
                    type="button"
                    :aria-label="`Tirar ${piece.name} da lista`"
                    title="Tirar da lista"
                    @click="
                      serviceAsk = { kind: 'remove', key: block.field, index }
                    "
                  >
                    <span class="i-lucide-x size-3.5" aria-hidden="true" />
                  </button>
                </span>
                <div v-if="photosFor(piece.name).length" class="rp-asm__photos">
                  <button
                    v-for="photo in photosFor(piece.name)"
                    :key="photo.id"
                    type="button"
                    class="rp-asm__photo"
                    :title="`Foto do cliente: ${piece.name}`"
                    @click="openPhoto(photo, photosFor(piece.name))"
                  >
                    <img
                      :src="photoUrl(photo)"
                      :alt="piece.name"
                      loading="lazy"
                    />
                  </button>
                </div>
                <span v-else class="rp-asm__nophoto">
                  <span>Sem foto no chat</span>
                  <button
                    v-if="conversationId"
                    type="button"
                    class="rp-asm__askphoto"
                    :aria-expanded="
                      photoAsk?.key === `${block.field}:${piece.line}`
                    "
                    @click="askPhoto(block.field, piece)"
                  >
                    <span class="i-lucide-camera size-3.5" aria-hidden="true" />
                    Pedir foto
                  </button>
                </span>
                <div
                  v-if="photoAsk?.key === `${block.field}:${piece.line}`"
                  class="rp-photoask"
                  role="dialog"
                  :aria-label="`Pedir foto de ${piece.name}`"
                  @keydown.esc.stop="photoAsk = null"
                >
                  <p class="rp-photoask__title">
                    <span class="i-lucide-camera size-4" aria-hidden="true" />
                    Pedir foto ao cliente
                  </p>
                  <textarea
                    v-model="photoAsk.text"
                    rows="3"
                    maxlength="1000"
                    aria-label="Mensagem para o cliente"
                  />
                  <p class="rp-photoask__note">
                    Sai no WhatsApp do cliente assim que você enviar. Como toda
                    mensagem sua, ela pausa a IA deste cliente.
                  </p>
                  <div class="rp-confirm__actions">
                    <button
                      type="button"
                      class="rp-confirm__cancel"
                      :disabled="photoSending"
                      @click="photoAsk = null"
                    >
                      Cancelar
                    </button>
                    <button
                      type="button"
                      class="rp-confirm__ok"
                      :disabled="photoSending || !photoAsk.text.trim()"
                      @click="sendPhotoAsk"
                    >
                      {{ photoSending ? 'Enviando…' : 'Enviar ao cliente' }}
                    </button>
                  </div>
                </div>
              </li>
            </ul>
            <div class="rp-asm__foot">
              <small v-if="assemblyPending(form[block.field])">
                Falta dizer quais móveis ou orçar o pedido novo.
              </small>
              <button
                type="button"
                class="rp-link"
                @click="askPiece(block.field)"
              >
                Colocar móvel
              </button>
            </div>
          </template>
          <p v-else-if="assemblyMode(block.field) === 'no'" class="rp-asm__no">
            <span class="i-lucide-circle-slash size-4" aria-hidden="true" />
            {{
              assemblyReason(block.field)
                ? `Não precisa: ${assemblyReason(block.field)}`
                : 'Não precisa'
            }}
          </p>
          <p v-else-if="!assemblyMode(block.field)" class="rp-hint">
            Não informado na conversa.
          </p>
        </div>
        <div v-if="hasServices(form)" class="rp-services__foot">
          <span>O cliente desistiu dos serviços?</span>
          <button
            type="button"
            class="rp-services__clear"
            :disabled="isSaving"
            @click="serviceAsk = { kind: 'clear' }"
          >
            Tirar todos os serviços
          </button>
        </div>
        <ServiceConfirm
          v-if="serviceAsk"
          :ask="serviceAsk"
          :values="form"
          note="Já fica salvo no perfil e vale para o contrato que ainda não saiu. O valor não muda sozinho: confira se o preço continua o mesmo."
          @confirm="saveServices"
          @cancel="serviceAsk = null"
        />
      </section>

      <!-- Observações em grupos -->
      <section class="rp-card" aria-labelledby="rp-notes-title">
        <header class="rp-card__head">
          <h4 id="rp-notes-title">Observações</h4>
          <button
            v-if="noteGroups.length"
            type="button"
            class="rp-link"
            @click="editingNotes = !editingNotes"
          >
            {{ editingNotes ? 'Ver em grupos' : 'Editar texto' }}
          </button>
        </header>
        <div v-if="noteGroups.length && !editingNotes" class="rp-notes">
          <article
            v-for="group in noteGroups"
            :key="group.key"
            class="rp-note"
            :class="`is-${group.tone}`"
          >
            <h5>
              <span :class="group.icon" class="size-3.5" aria-hidden="true" />
              {{ group.key }}
            </h5>
            <ul>
              <li v-for="line in group.lines" :key="line">{{ line }}</li>
            </ul>
          </article>
        </div>
        <label v-else class="rotta-contact-profile__field">
          <textarea
            v-model="form.observations"
            rows="4"
            aria-label="Observações"
            placeholder="Uma informação por linha. Ex.: Pagamento: 20% de sinal"
          />
        </label>
      </section>

      <div class="rotta-contact-profile__footer">
        <span v-if="isDirty" class="rotta-contact-profile__dirty">
          Alterações não salvas
        </span>
        <span v-else class="rotta-contact-profile__saved">
          Sincronizado com o contato
        </span>
        <button
          type="submit"
          class="rotta-contact-profile__save"
          :disabled="!isDirty || isSaving || !contact.id"
          :aria-busy="isSaving"
        >
          {{ isSaving ? 'Salvando…' : 'Salvar perfil' }}
        </button>
      </div>
    </form>

    <DriverOfferWindow
      v-if="driverOpen"
      v-model:driver-value="form.driver_value"
      v-model:helpers-value="form.driver_value_helpers"
      :opened-at="driverOpen"
      :profile="form"
      :client="contactName()"
      :signed-total="signedTotal"
      :schedule="paymentSchedule"
      :cubage="cubage?.m3"
      :dirty="isDirty"
      :saving="isSaving"
      @typed="markDirty"
      @save="save"
      @close="driverOpen = 0"
    />

    <SimulatorWindow
      v-if="simulatorOpen"
      :opened-at="simulatorOpen"
      :items="form.items"
      :disassembly="
        assemblyPieces(form.disassembly_items).map(piece => piece.line)
      "
      :client="contactName()"
      @close="simulatorOpen = 0"
    />

    <section
      class="rotta-contact-profile__activity"
      aria-labelledby="rotta-contact-activity-title"
    >
      <h4 id="rotta-contact-activity-title" class="rp-activity-title">
        Informações do contato
      </h4>
      <dl class="rotta-contact-profile__metadata">
        <div>
          <dt>Primeiro contato</dt>
          <dd>{{ formatDate(contact.created_at) }}</dd>
        </div>
        <div>
          <dt>Última atividade</dt>
          <dd>{{ formatDate(contact.last_activity_at) }}</dd>
        </div>
        <div>
          <dt>Visto no WhatsApp</dt>
          <dd>{{ formatDate(whatsappLastSeen) }}</dd>
        </div>
      </dl>
    </section>

    <GalleryView
      v-if="galleryAttachment"
      :show="Boolean(galleryAttachment)"
      :attachment="galleryAttachment"
      :all-attachments="galleryAll"
      @close="galleryAttachment = null"
      @update:show="value => !value && (galleryAttachment = null)"
    />
  </section>
</template>

<style scoped>
/* Inset grouped form: soft filled fields, hairline sections, one accent. */
.rotta-contact-profile {
  margin: 0 1rem 1rem;
  overflow: hidden;
  container-type: inline-size;
  @apply bg-n-solid-1 border border-n-weak;
  border-radius: 0.875rem;
  box-shadow: 0 1px 2px rgb(15 23 42 / 0.04);
}

.rotta-contact-profile__header,
.rotta-contact-profile__section-heading,
.rotta-contact-profile__footer,
.rotta-contact-profile__helper {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 0.75rem;
}

.rotta-contact-profile__header {
  padding: 0.875rem 0.875rem 0.75rem 1rem;
}

.rotta-contact-profile__ai {
  display: inline-flex;
  flex-shrink: 0;
  align-items: center;
  gap: 0.35rem;
  height: 2rem;
  padding: 0 0.8rem;
  @apply text-n-brand;
  background: rgb(var(--brand) / 0.1);
  border: 0;
  border-radius: 999px;
  font-size: 0.75rem;
  font-weight: 600;
  cursor: pointer;
  transition:
    background-color 0.15s ease,
    transform 0.1s ease;
}

.rotta-contact-profile__ai:hover:not(:disabled) {
  background: rgb(var(--brand) / 0.18);
}

.rotta-contact-profile__ai:active:not(:disabled) {
  transform: scale(0.97);
}

.rotta-contact-profile__ai:disabled {
  cursor: progress;
  opacity: 0.6;
}

.rotta-contact-profile__header h3,
.rotta-contact-profile__section-heading h4 {
  margin: 0;
  @apply text-n-slate-12;
  font-weight: 600;
  letter-spacing: -0.01em;
}

.rotta-contact-profile__header h3 {
  font-size: 0.9375rem;
}

.rotta-contact-profile__section-heading h4 {
  font-size: 0.8125rem;
}

.rotta-contact-profile__header p,
.rotta-contact-profile__section-heading p {
  margin: 0.125rem 0 0;
  @apply text-n-slate-10;
  font-size: 0.75rem;
  line-height: 1.35;
}

.rotta-contact-profile__form,
.rotta-contact-profile__activity {
  display: flex;
  flex-direction: column;
  gap: 0.875rem;
  padding: 0.25rem 1rem 1rem;
}

.rotta-contact-profile__grid {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: 0.75rem;
}

.rotta-contact-profile__maps {
  display: flex;
  margin: 0.25rem 0 0.5rem;
}

.rotta-contact-profile__with-map {
  display: flex;
  align-items: center;
  gap: 0.5rem;
}

.rotta-contact-profile__field {
  display: flex;
  flex-direction: column;
  min-width: 0;
  gap: 0.3rem;
}

.rotta-contact-profile__field > span,
.rotta-contact-profile__field > label,
.rotta-contact-profile__helper > span,
.rotta-contact-profile__metadata dt {
  @apply text-n-slate-11;
  font-size: 0.75rem;
  font-weight: 500;
}

.rotta-contact-profile__field input,
.rotta-contact-profile__field textarea {
  width: 100%;
  min-width: 0;
  margin: 0;
  padding: 0.55rem 0.7rem;
  @apply text-n-slate-12 bg-n-alpha-1;
  border: 1px solid transparent;
  border-radius: 0.625rem;
  font-size: 0.8125rem;
  line-height: 1.4;
  transition:
    background-color 0.15s ease,
    border-color 0.15s ease,
    box-shadow 0.15s ease;
}

.rotta-contact-profile__field input {
  height: 2.375rem;
}

.rotta-contact-profile__field input::placeholder,
.rotta-contact-profile__field textarea::placeholder {
  @apply text-n-slate-9;
}

.rotta-contact-profile__field input:hover,
.rotta-contact-profile__field textarea:hover {
  @apply bg-n-alpha-2;
}

.rotta-contact-profile__field textarea {
  min-height: 4.5rem;
  resize: vertical;
}

.rotta-contact-profile__field.is-pending textarea {
  background: rgb(245 176 66 / 0.14);
  border-color: rgb(214 148 40 / 0.55);
}

.rotta-contact-profile__field.is-pending > span,
.rotta-contact-profile__field > small {
  color: rgb(168 104 18);
}

.rotta-contact-profile__field > small {
  font-size: 0.6875rem;
  line-height: 1.3;
}

:global(.dark .rotta-contact-profile__field.is-pending > span),
:global(.dark .rotta-contact-profile__field > small) {
  color: rgb(240 190 110);
}

.rotta-contact-profile__field input:focus,
.rotta-contact-profile__field textarea:focus {
  @apply bg-n-solid-1;
  border-color: rgb(var(--brand));
  outline: none;
  box-shadow: 0 0 0 3px rgb(var(--brand) / 0.16);
}

.rotta-contact-profile__services,
.rotta-contact-profile__activity {
  @apply border-t border-n-weak;
}

.rotta-contact-profile__services {
  display: flex;
  flex-direction: column;
  gap: 0.75rem;
  padding-top: 0.875rem;
}

.rotta-contact-profile__helpers {
  display: flex;
  flex-direction: column;
  overflow: hidden;
  @apply bg-n-alpha-1;
  border-radius: 0.625rem;
}

.rotta-contact-profile__helper {
  min-height: 2.75rem;
  padding: 0.375rem 0.5rem 0.375rem 0.75rem;
}

.rotta-contact-profile__helper + .rotta-contact-profile__helper {
  @apply border-t border-n-weak;
}

.rotta-contact-profile__helper > span {
  @apply text-n-slate-12;
  font-size: 0.8125rem;
  font-weight: 400;
}

/* One capsule, like a system stepper: − | count | + */
.rotta-contact-profile__stepper {
  display: inline-flex;
  align-items: center;
  overflow: hidden;
  @apply bg-n-solid-1 border border-n-weak;
  border-radius: 999px;
}

.rotta-contact-profile__stepper button {
  display: grid;
  place-items: center;
  width: 2rem;
  height: 1.875rem;
  @apply text-n-slate-12;
  background: transparent;
  border: 0;
  cursor: pointer;
  transition: background-color 0.12s ease;
}

.rotta-contact-profile__stepper button:hover:not(:disabled) {
  @apply bg-n-alpha-2;
}

.rotta-contact-profile__stepper button:active:not(:disabled) {
  @apply bg-n-alpha-3;
}

.rotta-contact-profile__stepper button:focus-visible {
  outline: 2px solid rgb(var(--brand));
  outline-offset: -2px;
}

.rotta-contact-profile__stepper button:disabled {
  cursor: not-allowed;
  opacity: 0.35;
}

.rotta-contact-profile__stepper output {
  display: grid;
  min-width: 1.75rem;
  place-items: center;
  @apply text-n-slate-12 border-x border-n-weak;
  font-size: 0.8125rem;
  font-variant-numeric: tabular-nums;
  font-weight: 600;
  line-height: 1.875rem;
}

.rotta-contact-profile__footer {
  padding-top: 0.125rem;
}

.rotta-contact-profile__dirty,
.rotta-contact-profile__saved {
  display: inline-flex;
  align-items: center;
  gap: 0.375rem;
  @apply text-n-slate-10;
  font-size: 0.75rem;
}

.rotta-contact-profile__dirty::before,
.rotta-contact-profile__saved::before {
  content: '';
  width: 0.4375rem;
  height: 0.4375rem;
  border-radius: 999px;
  background: #22a06b;
}

.rotta-contact-profile__dirty {
  color: #b45309;
}

.rotta-contact-profile__dirty::before {
  background: #f59e0b;
}

.rotta-contact-profile__save {
  height: 2.125rem;
  padding: 0 1rem;
  color: #fff;
  background: rgb(var(--brand));
  border: 0;
  border-radius: 999px;
  font-size: 0.8125rem;
  font-weight: 600;
  cursor: pointer;
  transition:
    background-color 0.15s ease,
    transform 0.1s ease;
}

.rotta-contact-profile__save:hover:not(:disabled) {
  background: rgb(var(--blue-10));
}

.rotta-contact-profile__save:active:not(:disabled) {
  transform: scale(0.98);
}

.rotta-contact-profile__save:disabled {
  cursor: not-allowed;
  @apply text-n-slate-10 bg-n-alpha-2;
}

.rotta-contact-profile__ai:focus-visible,
.rotta-contact-profile__save:focus-visible {
  outline: 2px solid rgb(var(--brand));
  outline-offset: 2px;
}

.rotta-contact-profile__activity {
  gap: 0.625rem;
  padding-top: 0.875rem;
}

.rotta-contact-profile__metadata {
  display: grid;
  grid-template-columns: 1fr;
  gap: 0.5rem;
  margin: 0;
}

.rotta-contact-profile__metadata div {
  display: flex;
  align-items: baseline;
  justify-content: space-between;
  gap: 0.75rem;
}

.rotta-contact-profile__metadata dt {
  @apply text-n-slate-10;
  font-weight: 400;
}

.rotta-contact-profile__metadata dd {
  margin: 0;
  @apply text-n-slate-12;
  font-size: 0.75rem;
  font-variant-numeric: tabular-nums;
  text-align: right;
}

/* ---------- 18/12: perfil visual (macOS inset groups) ---------- */
.rp-hero {
  display: grid;
  grid-template-columns: minmax(0, 1.35fr) minmax(0, 1fr) minmax(0, 1fr);
  gap: 0.5rem;
}

.rp-tile {
  display: flex;
  flex-direction: column;
  gap: 0.2rem;
  min-width: 0;
  padding: 0.625rem 0.75rem;
  @apply bg-n-alpha-1;
  border-radius: 0.75rem;
}

.rp-tile--freight {
  background: linear-gradient(
    160deg,
    rgb(var(--rotta-accent-rgb, 181 100 60) / 0.16),
    rgb(var(--rotta-accent-rgb, 181 100 60) / 0.07)
  );
  box-shadow: inset 0 0 0 1px rgb(var(--rotta-accent-rgb, 181 100 60) / 0.22);
}

.rp-tile__label {
  display: inline-flex;
  align-items: center;
  gap: 0.3rem;
  @apply text-n-slate-11;
  font-size: 0.6875rem;
  font-weight: 600;
  line-height: 1.125rem;
}

.rp-tile--freight .rp-tile__label {
  color: var(--rotta-accent-ink, #9a5230);
}

/* The global input rule is very specific: the big money fields need !important. */
.rotta-contact-profile .rp-tile input.rp-tile__money {
  width: 100% !important;
  min-width: 0;
  height: 2.25rem !important;
  margin: 0 0 0 -0.3rem !important;
  padding: 0 0.3rem !important;
  @apply text-n-slate-12;
  background: transparent !important;
  border: 1px solid transparent !important;
  border-radius: 0.5rem !important;
  outline: none !important;
  box-shadow: none !important;
  font-size: 1.5rem !important;
  font-weight: 700 !important;
  font-variant-numeric: tabular-nums;
  letter-spacing: -0.02em;
}

.rotta-contact-profile .rp-tile--freight input.rp-tile__money {
  color: var(--rotta-accent-ink, #8a4527);
}

.rotta-contact-profile .rp-tile input.rp-tile__money--small {
  font-size: 1.125rem !important;
}

.rotta-contact-profile .rp-tile input.rp-tile__money:hover {
  background: rgb(var(--slate-12) / 0.05) !important;
}

.rotta-contact-profile .rp-tile input.rp-tile__money:focus {
  @apply bg-n-solid-1;
  border-color: rgb(var(--brand)) !important;
  outline: none;
  box-shadow: 0 0 0 3px rgb(var(--brand) / 0.16) !important;
}

.rp-tile__cube {
  @apply text-n-slate-12;
  font-size: 1.125rem;
  font-weight: 700;
  font-variant-numeric: tabular-nums;
  line-height: 2.25rem;
}

.rp-tile__cube.is-empty {
  @apply text-n-slate-9;
}

.rp-tile__foot {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  column-gap: 0.25rem;
  @apply text-n-slate-10;
  font-size: 0.6875rem;
  line-height: 1.35;
}

.rp-lowprice {
  display: flex;
  gap: 0.6rem;
  align-items: flex-start;
  padding: 0.7rem 0.85rem;
  color: var(--f-amber);
  background: var(--f-amber-soft);
  border-radius: 0.75rem;
  font-size: 0.8125rem;
  line-height: 1.45;
}

.rp-lowprice > span {
  flex-shrink: 0;
  margin-top: 0.15rem;
}

.rp-lowprice strong {
  font-weight: 650;
}

.rp-lowprice p {
  margin: 0.125rem 0 0;
  color: var(--f-ink);
}

.rp-lowprice b {
  white-space: nowrap;
}

.rp-tile__note {
  @apply text-n-slate-11;
}

.rp-tile__again {
  display: inline-flex;
  gap: 0.35rem;
  align-items: center;
  align-self: flex-start;
  min-height: 1.75rem;
  margin-top: 0.25rem;
  padding: 0 0.7rem;
  color: var(--rotta-accent-ink, #994f2b);
  background: rgb(var(--rotta-accent-rgb, 176 98 58) / 0.12);
  border: 0;
  border-radius: 999px;
  font-size: 0.75rem;
  font-weight: 600;
  cursor: pointer;
  transition: transform 120ms ease-out;
}

.rp-tile__again:active:not(:disabled) {
  transform: scale(0.97);
}

.rp-tile__again:disabled {
  cursor: progress;
  opacity: 0.7;
}

.rp-tile__again:focus-visible {
  outline: 2px solid rgb(var(--brand));
  outline-offset: 2px;
}

@media (pointer: coarse) {
  .rp-tile__again {
    min-height: 2.75rem;
  }
}

.rp-tile--freight .rp-tile__foot {
  color: var(--rotta-accent-ink, #8a5a42);
}

.rp-card {
  display: flex;
  flex-direction: column;
  gap: 0.625rem;
  padding: 0.75rem;
  @apply bg-n-solid-2 border border-n-weak;
  border-radius: 0.875rem;
}

.rp-card__head {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 0.5rem;
  min-height: 1.75rem;
}

.rp-card__head h4 {
  margin: 0;
  @apply text-n-slate-12;
  font-size: 0.8125rem;
  font-weight: 600;
}

.rp-card__side {
  display: inline-flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: flex-end;
  gap: 0.375rem;
}

.rp-simulate {
  display: inline-flex;
  align-items: center;
  gap: 0.3rem;
  min-height: 1.75rem;
  padding: 0 0.7rem;
  color: rgb(var(--brand));
  background: rgb(var(--brand) / 0.12);
  border: 0;
  border-radius: 999px;
  font-size: 0.75rem;
  font-weight: 600;
  cursor: pointer;
}

.rp-simulate:hover:not(:disabled) {
  background: rgb(var(--brand) / 0.2);
}

.rp-simulate:focus-visible {
  outline: 2px solid rgb(var(--brand));
  outline-offset: 2px;
}

.rp-simulate:disabled {
  opacity: 0.5;
  cursor: default;
}

@media (max-width: 720px) {
  .rp-simulate {
    min-height: 2.75rem;
    padding: 0 0.95rem;
  }
}

.rp-chip {
  padding: 0.15rem 0.55rem;
  @apply text-n-slate-11 bg-n-alpha-2;
  border-radius: 999px;
  font-size: 0.6875rem;
  font-weight: 600;
  font-variant-numeric: tabular-nums;
}

/* Paradas da rota: bolinha verde (coleta) e vermelha (entrega), uma linha cada. */
.rp-stop {
  position: relative;
  display: grid;
  grid-template-columns: 0.75rem 3.6rem minmax(8.5rem, 0.7fr) minmax(0, 1.3fr) auto;
  align-items: center;
  gap: 0.5rem;
}

.rp-stop__dot {
  width: 0.625rem;
  height: 0.625rem;
  border-radius: 999px;
}

.rp-stop--origin .rp-stop__dot {
  background: #3f8f5a;
  box-shadow: 0 0 0 3px rgb(63 143 90 / 0.18);
}

.rp-stop--destination .rp-stop__dot {
  background: #c8453b;
  box-shadow: 0 0 0 3px rgb(200 69 59 / 0.18);
}

.rp-stop--origin::after {
  position: absolute;
  top: calc(50% + 0.55rem);
  left: 0.27rem;
  height: 1.3rem;
  width: 2px;
  content: '';
  background: repeating-linear-gradient(
    to bottom,
    rgb(var(--slate-8)) 0 3px,
    transparent 3px 6px
  );
}

.rp-stop__label {
  @apply text-n-slate-11;
  font-size: 0.75rem;
  font-weight: 600;
}

.rotta-contact-profile .rp-stop input.rp-stop__city,
.rotta-contact-profile .rp-stop input.rp-stop__address {
  width: 100%;
  min-width: 0;
  height: 2.125rem;
  margin: 0 !important;
  padding: 0.4rem 0.65rem;
  @apply text-n-slate-12 bg-n-alpha-1;
  border: 1px solid transparent;
  border-radius: 0.5625rem;
  font-size: 0.8125rem;
}

.rotta-contact-profile .rp-stop input.rp-stop__city {
  font-weight: 600;
}

.rotta-contact-profile .rp-stop input.rp-stop__address {
  @apply text-n-slate-11;
}

.rotta-contact-profile .rp-stop input:focus {
  @apply bg-n-solid-1;
  border-color: rgb(var(--brand));
  outline: none;
  box-shadow: 0 0 0 3px rgb(var(--brand) / 0.16);
}

.rp-cube {
  @apply bg-n-alpha-1;
  border-radius: 0.625rem;
}

.rp-cube summary {
  display: flex;
  align-items: center;
  gap: 0.35rem;
  padding: 0.5rem 0.7rem;
  @apply text-n-slate-11;
  font-size: 0.75rem;
  font-weight: 600;
  cursor: pointer;
  list-style: none;
}

.rp-cube summary::after {
  margin-inline-start: auto;
  content: '›';
  font-size: 0.95rem;
  transition: transform 0.15s ease;
}

.rp-cube[open] summary::after {
  transform: rotate(90deg);
}

.rp-cube ul {
  max-height: 14rem;
  margin: 0;
  padding: 0 0.7rem 0.5rem;
  overflow: auto;
  list-style: none;
}

.rp-cube li {
  display: grid;
  grid-template-columns: 2.2rem minmax(0, 1fr) auto;
  gap: 0.4rem;
  padding: 0.3rem 0;
  @apply border-t border-n-weak text-n-slate-12;
  font-size: 0.75rem;
}

.rp-cube__qty,
.rp-cube__m3 {
  font-variant-numeric: tabular-nums;
}

.rp-cube__qty {
  @apply text-n-slate-10;
}

.rp-cube__m3 {
  font-weight: 600;
}

.rp-cube__name em {
  margin-inline-start: 0.3rem;
  color: #a86812;
  font-size: 0.6875rem;
  font-style: normal;
}

.rp-hint {
  margin: 0;
  @apply text-n-slate-10;
  font-size: 0.72rem;
}

.rp-helpers {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: 0.5rem;
}

.rp-helper {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 0.5rem;
  padding: 0.35rem 0.4rem 0.35rem 0.7rem;
  @apply bg-n-alpha-1 text-n-slate-12;
  border-radius: 0.625rem;
  font-size: 0.78rem;
}

.rp-asm {
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
  padding: 0.625rem 0.7rem;
  @apply bg-n-alpha-1;
  border: 1px solid transparent;
  border-radius: 0.75rem;
}

.rp-asm.is-pending {
  background: rgb(245 176 66 / 0.12);
  border-color: rgb(214 148 40 / 0.45);
}

.rp-asm__head {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 0.5rem;
}

.rp-asm__title {
  display: inline-flex;
  align-items: center;
  gap: 0.4rem;
  @apply text-n-slate-12;
  font-size: 0.8125rem;
  font-weight: 600;
}

/* Controle segmentado do macOS: Sim | Não */
.rp-seg {
  display: inline-flex;
  padding: 2px;
  @apply bg-n-alpha-2;
  border-radius: 0.5rem;
}

.rp-seg button {
  min-width: 3rem;
  height: 1.625rem;
  padding: 0 0.7rem;
  @apply text-n-slate-11;
  background: transparent;
  border: 0;
  border-radius: 0.375rem;
  font-size: 0.75rem;
  font-weight: 600;
  cursor: pointer;
  transition:
    background-color 0.15s ease,
    color 0.15s ease;
}

.rp-seg button.is-on {
  color: #fff;
  background: #3f8f5a;
  box-shadow: 0 1px 2px rgb(0 0 0 / 0.18);
}

.rp-seg button.is-on.is-no {
  @apply text-n-slate-12 bg-n-solid-1;
}

.rp-seg button:focus-visible {
  outline: 2px solid rgb(var(--brand));
  outline-offset: 1px;
}

.rp-confirm {
  display: grid;
  grid-template-columns: auto minmax(0, 1fr);
  gap: 0.25rem 0.6rem;
  padding: 0.7rem 0.75rem;
  @apply bg-n-solid-1;
  border-radius: 0.75rem;
  box-shadow:
    0 0 0 1px rgb(var(--slate-12) / 0.1),
    0 10px 28px rgb(0 0 0 / 0.16);
  animation: rp-confirm-in 160ms cubic-bezier(0.23, 1, 0.32, 1);
}

@keyframes rp-confirm-in {
  from {
    opacity: 0;
    transform: scale(0.97);
  }
}

.rp-confirm__icon {
  width: 1.25rem;
  height: 1.25rem;
  margin-top: 0.1rem;
  color: #d69428;
}

.rp-confirm__text {
  display: flex;
  flex-direction: column;
  gap: 0.15rem;
  @apply text-n-slate-11;
  font-size: 0.78rem;
  line-height: 1.35;
}

.rp-confirm__text strong {
  @apply text-n-slate-12;
  font-size: 0.8125rem;
}

.rp-confirm__text small {
  @apply text-n-slate-10;
  font-size: 0.6875rem;
}

.rp-confirm__actions {
  display: flex;
  grid-column: 1 / -1;
  justify-content: flex-end;
  gap: 0.4rem;
  margin-top: 0.4rem;
}

.rp-confirm__actions button {
  height: 1.875rem;
  padding: 0 0.85rem;
  border: 0;
  border-radius: 0.5rem;
  font-size: 0.78rem;
  font-weight: 600;
  cursor: pointer;
}

.rp-confirm__cancel {
  @apply text-n-slate-12 bg-n-alpha-2;
}

.rp-confirm__ok {
  color: #fff;
  background: #3f8f5a;
}

.rp-confirm__ok.is-danger {
  background: #c8453b;
}

.rp-confirm__actions button:focus-visible {
  outline: 2px solid rgb(var(--brand));
  outline-offset: 2px;
}

@media (prefers-reduced-motion: reduce) {
  .rp-confirm {
    animation: none;
  }
}

.rp-asm__list {
  display: flex;
  flex-direction: column;
  gap: 0.375rem;
  margin: 0;
  padding: 0;
  list-style: none;
}

.rp-asm__list li {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 0.5rem;
  padding: 0.4rem 0.4rem 0.4rem 0.6rem;
  @apply bg-n-solid-1;
  border-radius: 0.5625rem;
  box-shadow: 0 1px 1px rgb(15 23 42 / 0.05);
}

.rp-asm__list li.is-pending {
  background: rgb(255 244 222);
  box-shadow: inset 3px 0 0 #d69428;
}

.rp-asm__item {
  display: flex;
  flex: 1 1 0;
  flex-direction: column;
  min-width: 0;
}

.rp-asm__change {
  display: inline-flex;
  flex: 0 0 auto;
  margin-inline-start: auto;
}

.rp-asm__change button {
  display: grid;
  width: 1.875rem;
  height: 1.875rem;
  padding: 0;
  place-items: center;
  @apply text-n-slate-11;
  background: transparent;
  border: 0;
  border-radius: 0.5rem;
}

.rp-asm__change button:hover {
  @apply text-n-slate-12 bg-n-alpha-2;
}

.rp-services__foot {
  display: flex;
  flex-wrap: wrap;
  gap: 0.5rem;
  align-items: center;
  justify-content: space-between;
  padding-top: 0.625rem;
  @apply text-n-slate-11;
  font-size: 0.78rem;
}

.rp-services__clear {
  min-height: 2rem;
  padding: 0 0.85rem;
  font-weight: 600;
  color: #a24a42;
  background: rgb(178 78 68 / 0.12);
  border: 0;
  border-radius: 999px;
}

.dark .rp-services__clear {
  color: #eba39b;
}

@media (pointer: coarse) {
  .rp-asm__change button {
    width: 2.5rem;
    height: 2.5rem;
  }

  .rp-services__clear {
    min-height: 2.5rem;
  }
}

.rp-asm__name {
  overflow: hidden;
  @apply text-n-slate-12;
  font-size: 0.8125rem;
  text-overflow: ellipsis;
}

.rp-asm__name b {
  margin-inline-end: 0.2rem;
  color: var(--rotta-accent-ink, #b5643c);
}

.rp-asm__note {
  color: #a86812;
  font-size: 0.6875rem;
}

.rp-asm__photos {
  display: flex;
  flex-shrink: 0;
  gap: 0.25rem;
}

.rp-asm__photo {
  width: 2.5rem;
  height: 2.5rem;
  padding: 0;
  overflow: hidden;
  border: 0;
  border-radius: 0.5rem;
  box-shadow: 0 0 0 1px rgb(var(--slate-12) / 0.1);
  cursor: zoom-in;
  transition: transform 0.12s ease;
}

.rp-asm__photo:hover {
  transform: scale(1.06);
}

.rp-asm__photo img {
  width: 100%;
  height: 100%;
  object-fit: cover;
}

.rp-asm__nophoto {
  display: inline-flex;
  flex-shrink: 0;
  align-items: center;
  gap: 0.5rem;
  @apply text-n-slate-9;
  font-size: 0.6875rem;
}

/* Botão "Pedir foto": cápsula tingida, como as ações do Mensagens no iOS. */
.rp-asm__askphoto {
  display: inline-flex;
  align-items: center;
  gap: 0.3rem;
  height: 1.625rem;
  padding: 0 0.65rem;
  border: 0;
  border-radius: 999px;
  font-size: 0.72rem;
  font-weight: 600;
  color: var(--rotta-accent-ink, #9a4a22);
  background: rgb(var(--rotta-accent-rgb, 193 102 58) / 0.12);
  cursor: pointer;
  transition:
    background-color 160ms ease,
    transform 120ms ease;
}

.rp-asm__askphoto:hover {
  background: rgb(var(--rotta-accent-rgb, 193 102 58) / 0.2);
}

.rp-asm__askphoto:active {
  transform: scale(0.96);
}

.rp-asm__askphoto:focus-visible {
  outline: 2px solid rgb(var(--brand));
  outline-offset: 2px;
}

:global(.dark .rp-asm__askphoto) {
  color: var(--rotta-accent-ink, #f0b48f);
  background: rgb(var(--rotta-accent-rgb, 240 180 143) / 0.14);
}

.rp-photoask {
  flex-basis: 100%;
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
  margin-top: 0.25rem;
  padding: 0.75rem;
  border-radius: 0.75rem;
  background: rgb(255 255 255 / 0.72);
  box-shadow:
    0 0 0 1px rgb(15 23 42 / 0.08),
    0 8px 24px -12px rgb(15 23 42 / 0.25);
  backdrop-filter: blur(18px) saturate(160%);
  animation: rp-photoask-in 200ms cubic-bezier(0.23, 1, 0.32, 1);
}

:global(.dark .rp-photoask) {
  background: rgb(38 38 42 / 0.78);
  box-shadow:
    0 0 0 1px rgb(255 255 255 / 0.08),
    0 8px 24px -12px rgb(0 0 0 / 0.6);
}

.rp-photoask__title {
  display: flex;
  align-items: center;
  gap: 0.4rem;
  margin: 0;
  font-size: 0.8125rem;
  font-weight: 600;
  @apply text-n-slate-12;
}

.rp-photoask textarea {
  margin: 0 !important;
  min-height: 4.5rem;
  padding: 0.55rem 0.65rem !important;
  border-radius: 0.625rem !important;
  font-size: 0.8125rem !important;
  line-height: 1.45;
  resize: vertical;
}

.rp-photoask__note {
  margin: 0;
  font-size: 0.6875rem;
  line-height: 1.4;
  @apply text-n-slate-10;
}

.rp-asm__no {
  display: flex;
  align-items: center;
  gap: 0.4rem;
  margin: 0;
  padding: 0.55rem 0.65rem;
  border-radius: 0.5625rem;
  font-size: 0.8125rem;
  @apply text-n-slate-11 bg-n-solid-1;
}

@keyframes rp-photoask-in {
  from {
    opacity: 0;
    transform: translateY(-4px) scale(0.98);
  }
}

@media (prefers-reduced-motion: reduce) {
  .rp-photoask {
    animation: none;
  }
}

.rp-asm__foot {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 0.5rem;
}

.rp-asm__foot small {
  color: rgb(168 104 18);
  font-size: 0.6875rem;
}

.rp-link {
  margin-inline-start: auto;
  padding: 0.15rem 0.35rem;
  color: rgb(var(--brand));
  background: transparent;
  border: 0;
  border-radius: 0.375rem;
  font-size: 0.75rem;
  font-weight: 600;
  cursor: pointer;
}

.rp-link:hover {
  @apply bg-n-alpha-2;
}

/* Observações: um cartão por assunto, cor e bolinha próprias. */
.rp-notes {
  display: grid;
  grid-template-columns: repeat(auto-fill, minmax(13rem, 1fr));
  gap: 0.5rem;
}

.rp-note {
  --tone: 120 120 120;
  padding: 0.55rem 0.7rem 0.6rem;
  background: rgb(var(--tone) / 0.08);
  border-radius: 0.6875rem;
  box-shadow: inset 3px 0 0 rgb(var(--tone));
}

.rp-note h5 {
  display: flex;
  align-items: center;
  gap: 0.35rem;
  margin: 0 0 0.3rem;
  color: rgb(var(--tone));
  font-size: 0.6875rem;
  font-weight: 700;
  letter-spacing: 0.01em;
}

.rp-note ul {
  display: flex;
  flex-direction: column;
  gap: 0.2rem;
  margin: 0;
  padding: 0;
  list-style: none;
}

.rp-note li {
  position: relative;
  padding-inline-start: 0.8rem;
  @apply text-n-slate-12;
  font-size: 0.78rem;
  line-height: 1.35;
}

.rp-note li::before {
  position: absolute;
  top: 0.45rem;
  left: 0.1rem;
  width: 0.35rem;
  height: 0.35rem;
  content: '';
  background: rgb(var(--tone));
  border-radius: 999px;
}

.rp-note.is-green {
  --tone: 47 125 79;
}
.rp-note.is-orange {
  --tone: 196 112 32;
}
.rp-note.is-blue {
  --tone: 52 104 168;
}
.rp-note.is-purple {
  --tone: 122 82 168;
}
.rp-note.is-teal {
  --tone: 30 128 128;
}
.rp-note.is-clay {
  --tone: 181 100 60;
}
.rp-note.is-indigo {
  --tone: 72 86 170;
}
.rp-note.is-gray {
  --tone: 110 110 118;
}

:global(.dark .rp-note.is-green) {
  --tone: 112 196 145;
}
:global(.dark .rp-note.is-orange) {
  --tone: 236 168 92;
}
:global(.dark .rp-note.is-blue) {
  --tone: 126 172 232;
}
:global(.dark .rp-note.is-purple) {
  --tone: 186 150 232;
}
:global(.dark .rp-note.is-teal) {
  --tone: 96 200 196;
}
:global(.dark .rp-note.is-clay) {
  --tone: 226 150 112;
}
:global(.dark .rp-note.is-indigo) {
  --tone: 150 160 236;
}
:global(.dark .rp-note.is-gray) {
  --tone: 170 170 178;
}

:global(.dark .rotta-contact-profile .rp-tile__again) {
  color: #eeb698;
  background: rgb(230 160 120 / 0.16);
}

:global(.dark .rp-tile--freight .rp-tile__label),
:global(.dark .rotta-contact-profile .rp-tile--freight input.rp-tile__money) {
  color: var(--rotta-accent-ink, #f0a882);
}

:global(.dark .rp-tile--freight .rp-tile__foot) {
  color: var(--rotta-accent-ink, #d4a088);
}

:global(.dark .rp-asm__list li.is-pending) {
  background: rgb(120 84 20 / 0.35);
}

.rp-activity-title {
  margin: 0;
  @apply text-n-slate-11;
  font-size: 0.75rem;
  font-weight: 600;
}

@container (max-width: 34rem) {
  .rp-stop {
    grid-template-columns: 0.75rem minmax(0, 1fr) auto;
    row-gap: 0.35rem;
  }

  .rp-stop__label {
    display: none;
  }

  .rotta-contact-profile .rp-stop input.rp-stop__address {
    grid-column: 2 / 3;
  }

  .rp-stop--origin::after {
    display: none;
  }

  .rp-hero {
    grid-template-columns: repeat(2, minmax(0, 1fr));
  }

  .rp-tile--freight {
    grid-column: 1 / -1;
  }
}

@container (max-width: 22rem) {
  .rp-hero,
  .rp-helpers {
    grid-template-columns: 1fr;
  }

  .rp-asm__list li {
    align-items: flex-start;
    flex-direction: column;
  }
}

/* The side panel is narrow on most screens: the pairs stack before the
   placeholders get cut. */
@container (max-width: 24rem) {
  .rotta-contact-profile__grid {
    grid-template-columns: 1fr;
  }
}

@media (max-width: 24rem) {
  .rotta-contact-profile__grid {
    grid-template-columns: 1fr;
  }

  .rotta-contact-profile__metadata div {
    align-items: flex-start;
    flex-direction: column;
    gap: 0.15rem;
  }

  .rotta-contact-profile__metadata dd {
    text-align: left;
  }
}

@media (prefers-reduced-motion: reduce) {
  .rotta-contact-profile__ai,
  .rotta-contact-profile__save,
  .rotta-contact-profile__stepper button,
  .rotta-contact-profile__field input,
  .rotta-contact-profile__field textarea {
    transition: none;
  }
}
</style>
