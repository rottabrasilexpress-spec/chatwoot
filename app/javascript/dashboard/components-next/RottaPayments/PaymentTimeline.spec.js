import { flushPromises, mount } from '@vue/test-utils';
import PaymentTimeline from './PaymentTimeline.vue';
import PaymentMark from './PaymentMark.vue';
import { paymentView } from 'dashboard/helper/rottaPayments';

const freight = (paid = []) => ({
  id: 'f1',
  status: 'active',
  docs: { contract: { state: 'signed', done_at: '2026-12-21T10:00:00-03:00' } },
  payments: {
    total: 5500,
    stages: [
      ['sinal', 20, 1100],
      ['coleta', 40, 2200],
      ['entrega', 40, 2200],
    ].map(([key, percent, amount]) => ({
      key,
      percent,
      amount,
      due_date: '2026-12-30',
      paid: paid.includes(key),
    })),
  },
});
const contact = stages => ({
  custom_attributes: { rotta_payments: { freights: { f1: { stages } } } },
});
const timeline = (paid, stages = {}) =>
  mount(PaymentTimeline, {
    props: { view: paymentView(contact(stages), freight(paid)) },
  });
const button = (wrapper, text) =>
  wrapper.findAll('button').find(item => item.text() === text);

describe('PaymentTimeline', () => {
  it('marks a parcel only after the day is confirmed', async () => {
    const wrapper = timeline([]);
    await button(wrapper, 'Marcar como paga').trigger('click');
    expect(wrapper.emitted('save')).toBeUndefined();
    await wrapper.find('input[type="date"]').setValue('2026-12-01');
    await wrapper.find('form').trigger('submit');
    expect(wrapper.emitted('save')[0][0]).toEqual({
      op: 'mark',
      stage: 'sinal',
      paid: true,
      paid_at: '2026-12-01T12:00:00-03:00',
    });
  });

  it('shows the receipt only in the parcel it paid and opens it', async () => {
    const receipt = { id: 9, kind: 'pdf', amount: 1100, paid_on: '2026-12-22' };
    const wrapper = mount(PaymentTimeline, {
      props: {
        view: paymentView(contact({}), freight(['sinal'])),
        receipts: { sinal: [receipt] },
      },
    });
    expect(wrapper.findAll('.fin-receipts')).toHaveLength(1);
    await wrapper.find('.fin-receipts button').trigger('click');
    expect(wrapper.emitted('receipt')[0]).toEqual([receipt, 'Sinal']);
  });

  it('shows a parcel paid in part and settles it with the rest', async () => {
    const wrapper = timeline(['sinal'], { coleta: { received: 1500 } });
    const part = wrapper.find('.is-part');
    expect(part.text()).toContain('Paga parcial');
    expect(part.find('.fin-part').text().replace(/\s/g, ' ')).toContain(
      'FaltaR$ 700,00'
    );
    await part.find('.fin-btn.is-good').trigger('click');
    expect(part.find('form .is-good').text().replace(/\s/g, ' ')).toBe(
      'Confirmar R$ 700,00'
    );
    await part.find('form').trigger('submit');
    expect(wrapper.emitted('save')[0][0]).toMatchObject({
      op: 'mark',
      stage: 'coleta',
      paid: true,
    });
  });

  it('asks twice before undoing a payment', async () => {
    vi.useFakeTimers();
    const wrapper = timeline(['sinal']);
    await button(wrapper, 'Desfazer').trigger('click');
    await button(wrapper, 'Voltar para pendente?').trigger('click');
    expect(wrapper.emitted('save')).toBeUndefined();
    vi.advanceTimersByTime(500);
    await button(wrapper, 'Voltar para pendente?').trigger('click');
    expect(wrapper.emitted('save')[0][0]).toMatchObject({ paid: false });
    vi.useRealTimers();
  });

  it('shows what the client said and lets the team answer', async () => {
    const wrapper = timeline(['sinal'], {
      coleta: {
        review: {
          reason: 'cliente_disse',
          quote: 'Feito!',
          at: '2026-12-22T15:02:00-03:00',
          message_id: 33,
        },
      },
    });
    expect(wrapper.text()).toContain('O cliente disse que pagou');
    await button(wrapper, 'Ver na conversa').trigger('click');
    expect(wrapper.emitted('message')[0]).toEqual([33]);
    await button(wrapper, 'Caiu, marcar paga').trigger('click');
    expect(wrapper.emitted('save')[0][0]).toMatchObject({
      op: 'mark',
      stage: 'coleta',
      paid: true,
    });
  });

  it('needs a reason to change the value of a parcel', async () => {
    const wrapper = timeline([]);
    await button(wrapper, 'Outro valor').trigger('click');
    await button(wrapper, 'Desconto').trigger('click');
    const inputs = wrapper.findAll('.fin-form input');
    await inputs[0].setValue('910,00');
    await wrapper.find('form').trigger('submit');
    expect(wrapper.emitted('save')).toBeUndefined();
    await inputs[1].setValue('mesa');
    await wrapper.find('form').trigger('submit');
    await flushPromises();
    expect(wrapper.emitted('save')[0][0]).toMatchObject({
      op: 'adjust',
      amount: -910,
      reason: 'mesa',
    });
  });
});

describe('PaymentMark', () => {
  it('says how many parcels were paid and stays out without a contract', () => {
    const shown = mount(PaymentMark, {
      props: { contact: {}, freight: freight(['sinal']) },
    });
    expect(shown.text()).toBe('1/3');
    const hidden = mount(PaymentMark, {
      props: { contact: {}, freight: { ...freight(), docs: {} } },
    });
    expect(hidden.find('.fin-mark').exists()).toBe(false);
  });
});
