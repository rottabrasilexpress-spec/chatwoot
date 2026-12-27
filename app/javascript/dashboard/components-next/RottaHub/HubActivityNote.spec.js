import { mount } from '@vue/test-utils';
import { createStore } from 'vuex';
import HubActivityNote from './HubActivityNote.vue';
import { hubDocWindow } from 'dashboard/helper/hubDocWindow';
import { paymentWindow } from 'dashboard/helper/rottaPayments';

const contactWith = (contract, stages = []) => ({
  id: 9,
  phone_number: '+5511988880000',
  custom_attributes: {
    rotta_hub: {
      linked: true,
      freights: [
        { id: 'f1', code: 'FT-1', docs: { contract }, payments: { stages } },
      ],
    },
  },
});

const waiting = {
  state: 'sent',
  envelope_id: 'e1',
  signers: [{ role: 'customer', status: 'waiting', phone: '11988880000' }],
};

const mountNote = (content, contact, rottaHub) =>
  mount(HubActivityNote, {
    props: {
      content: `Hub Rotta · ${content}`,
      attributes: rottaHub ? { rottaHub } : {},
      createdAt: 1_798_286_400,
    },
    global: {
      plugins: [
        createStore({
          getters: {
            getSelectedChat: () => ({ id: 501, meta: { sender: { id: 9 } } }),
            'contacts/getContact': () => () => contact,
          },
        }),
      ],
    },
  });

const SENT = 'Contrato enviado para assinatura';

describe('HubActivityNote', () => {
  it('offers to tell the client while the signature is missing', async () => {
    const wrapper = mountNote(SENT, contactWith(waiting), {
      doc: 'contract',
      freightId: 'f1',
      envelopeId: 'e1',
    });
    const buttons = wrapper.findAll('button');
    expect(buttons).toHaveLength(2);
    await buttons[0].trigger('click');
    expect(hubDocWindow).toMatchObject({
      contactId: 9,
      conversationId: 501,
      freightId: 'f1',
      docKey: 'contract',
    });
  });

  it('goes quiet once the contract was signed', () => {
    const wrapper = mountNote(SENT, contactWith({ state: 'signed' }));
    expect(wrapper.find('.tl-note').classes()).toContain('is-off');
    expect(wrapper.text()).not.toContain('Falta');
    expect(wrapper.findAll('button')).toHaveLength(1);
  });

  it('opens the payments of the client', async () => {
    const wrapper = mountNote(
      'Sinal pago · R$ 1.100,00 · comprovante lido pela IA',
      contactWith(waiting)
    );
    expect(wrapper.find('.tl-note__amount').text()).toBe('R$ 1.100,00');
    await wrapper.find('button').trigger('click');
    expect(paymentWindow).toMatchObject({
      open: true,
      contactId: 9,
      freightId: 'f1',
    });
  });

  it('shows a line it does not know, without a contact loaded', () => {
    const wrapper = mountNote('Algo <b>novo</b>', undefined);
    expect(wrapper.text()).toContain('Algo <b>novo</b>');
    expect(wrapper.find('button').exists()).toBe(false);
  });
});
