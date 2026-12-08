import { mount } from '@vue/test-utils';
import { ref } from 'vue';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import FormattedContent from './FormattedContent.vue';

const context = vi.hoisted(() => ({ variant: 'user', channelType: '' }));

vi.mock('../../provider.js', async () => {
  const { ref: vueRef } = await import('vue');
  return {
    useMessageContext: () => ({
      variant: vueRef(context.variant),
      inboxId: vueRef(7),
      isEmailInbox: vueRef(false),
    }),
  };
});

vi.mock('dashboard/composables/store', () => ({
  useMapGetter: () => ref(() => ({ channel_type: context.channelType })),
}));

const mountContent = content =>
  mount(FormattedContent, {
    props: { content },
    global: {
      directives: {
        dompurifyHtml: {
          beforeMount(element, binding) {
            element.innerHTML = binding.value;
          },
        },
      },
    },
  });

describe('FormattedContent', () => {
  beforeEach(() => {
    context.variant = 'user';
    context.channelType = 'Channel::Api';
  });

  it('marks message content for scoped compact typography', () => {
    const wrapper = mountContent('Linha 1\n\nLinha 2');

    expect(wrapper.classes()).toContain('rotta-message-content');
  });

  it('shows WhatsApp text the way the client sees it', () => {
    const wrapper = mountContent(
      '📦 *Seu orçamento atualizado*\nValor mantido\n\n' +
        '🚛 *Somente transporte*\n*R$ 3.000,00*\n_antes R$ 3.600,00_\n\n' +
        '*Valor:* ✅ *R$ 2.850,00*'
    );
    const html = wrapper.html();

    expect(wrapper.classes()).toContain('rotta-whatsapp-text');
    expect(html).toContain('<strong>Seu orçamento atualizado</strong>');
    expect(html).toContain('<strong>R$ 3.000,00</strong>');
    expect(html).toContain(
      '<strong>Valor:</strong> ✅ <strong>R$ 2.850,00</strong>'
    );
    expect(html).toContain('<em>antes R$ 3.600,00</em>');
    expect(wrapper.findAll('p')).toHaveLength(3);
  });

  it('keeps double-asterisk bold, strikes ~text~ and leaves loose asterisks alone', () => {
    const html = mountContent(
      '**negrito** e ~riscado~ e 5 * 3 = 15 e ~10 km'
    ).html();

    expect(html).toContain('<strong>negrito</strong>');
    expect(html).not.toContain('****');
    expect(html).toContain('<s>riscado</s>');
    expect(html).toContain('5 * 3 = 15 e ~10 km');
  });

  it('keeps private notes in markdown and compact', () => {
    context.variant = 'private';
    const wrapper = mountContent('*nota*\n\nOutra linha');

    expect(wrapper.classes()).not.toContain('rotta-whatsapp-text');
    expect(wrapper.html()).toContain('<em>nota</em>');
  });

  it('keeps email inbox content in markdown', () => {
    context.channelType = 'Channel::Email';
    const wrapper = mountContent('*texto*');

    expect(wrapper.classes()).not.toContain('rotta-whatsapp-text');
    expect(wrapper.html()).toContain('<em>texto</em>');
  });
});
