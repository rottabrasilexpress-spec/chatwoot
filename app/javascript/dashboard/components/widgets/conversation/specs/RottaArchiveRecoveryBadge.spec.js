import { mount } from '@vue/test-utils';
import RottaArchiveRecoveryBadge from '../RottaArchiveRecoveryBadge.vue';

const conversation = (labels, attention) => ({
  id: 5440,
  labels,
  additional_attributes: { rotta_caio_attention: attention },
});

const RECOVERED_INFO = {
  recovered_from_archive: true,
  archived_at: '2026-12-01T12:00:00Z',
  applied_at: '2026-12-08T17:26:00Z',
};

const mountBadge = props =>
  mount(RottaArchiveRecoveryBadge, {
    props,
    global: { stubs: { Icon: true } },
  });

describe('RottaArchiveRecoveryBadge', () => {
  it('shows the full text in the conversation header', () => {
    const wrapper = mountBadge({
      conversation: conversation(['caio-atencao'], RECOVERED_INFO),
    });

    expect(wrapper.find('.rotta-archive-recovery').exists()).toBe(true);
    expect(wrapper.text()).toBe('ROTTA_ARCHIVE_RECOVERY.LABEL');
  });

  it('shows the short text in the conversation list', () => {
    const wrapper = mountBadge({
      conversation: conversation(['caio-atencao'], RECOVERED_INFO),
      compact: true,
    });

    expect(wrapper.text()).toBe('ROTTA_ARCHIVE_RECOVERY.SHORT');
  });

  it('renders nothing for a conversation that was not recovered from the archive', () => {
    const wrapper = mountBadge({
      conversation: conversation(['caio-atencao'], {
        recovered_from_archive: false,
      }),
    });

    expect(wrapper.find('.rotta-archive-recovery').exists()).toBe(false);
  });

  it('renders nothing once Caio Atenção was removed', () => {
    const wrapper = mountBadge({
      conversation: conversation(['kelvin'], RECOVERED_INFO),
    });

    expect(wrapper.find('.rotta-archive-recovery').exists()).toBe(false);
  });

  it('renders nothing without a conversation', () => {
    const wrapper = mountBadge({});

    expect(wrapper.find('.rotta-archive-recovery').exists()).toBe(false);
  });
});
