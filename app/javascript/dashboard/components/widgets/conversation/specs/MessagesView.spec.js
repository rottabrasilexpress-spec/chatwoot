import MessagesView from '../MessagesView.vue';

describe('MessagesView', () => {
  it('does not mark messages read on automatic scroll or AI reply updates', () => {
    const dispatch = vi.fn();
    const context = {
      $nextTick: callback => callback(),
      scrollToBottom: vi.fn(),
      makeMessagesRead: () => dispatch('markMessagesRead', { id: 42 }),
    };
    MessagesView.methods.onScrollToMessage.call(context);
    expect(context.scrollToBottom).toHaveBeenCalledOnce();
    expect(dispatch).not.toHaveBeenCalled();
  });

  it('does not pull back who was taken to a message', () => {
    const target = { scrollIntoView: vi.fn() };
    vi.spyOn(document, 'getElementById').mockReturnValue(target);
    const context = {
      touched: false,
      $nextTick: callback => callback(),
      fetchPreviousMessages: vi.fn(),
    };
    MessagesView.methods.onScrollToMessage.call(context, { messageId: 7 });
    expect(target.scrollIntoView).toHaveBeenCalledOnce();
    expect(context.touched).toBe(true);
    vi.restoreAllMocks();
  });

  it('starts at the latest message when opening a conversation', () => {
    const panel = { addEventListener: vi.fn() };
    const context = {
      $el: { querySelector: vi.fn(() => panel) },
      $nextTick: callback => callback(),
      setScrollParams: vi.fn(),
      handleScroll: vi.fn(),
      scrollToLatestOnOpen: vi.fn(),
      scrollToBottom: vi.fn(),
    };

    MessagesView.methods.addScrollListener.call(context);

    expect(context.scrollToLatestOnOpen).toHaveBeenCalledOnce();
    expect(context.scrollToBottom).not.toHaveBeenCalled();
  });

  it('starts at the latest message after switching conversations', () => {
    const context = {
      currentChat: { id: 43 },
      $route: { query: {} },
      $nextTick: callback => callback(),
      fetchAllAttachmentsFromCurrentChat: vi.fn(),
      fetchSuggestions: vi.fn(),
      loadAllPreviousMessages: vi.fn(),
      resetReplyEditorHeight: vi.fn(),
      scrollToLatestOnOpen: vi.fn(),
    };

    MessagesView.watch.currentChat.call(context, { id: 43 }, { id: 42 });

    expect(context.scrollToLatestOnOpen).toHaveBeenCalledOnce();
    expect(context.loadAllPreviousMessages).toHaveBeenCalledOnce();
  });

  it('preserves an explicit message link instead of forcing the latest message', () => {
    const context = {
      $route: { query: { messageId: '123' } },
      scrollToLatest: vi.fn(),
    };

    MessagesView.methods.scrollToLatestOnOpen.call(context);

    expect(context.scrollToLatest).not.toHaveBeenCalled();
  });

  describe('when something changes height near the end', () => {
    // 1000 px of messages in a 400 px panel, at the end, then it grows.
    const keep = ({ grew, ...state }) => {
      const panel = {
        scrollHeight: 1000 + grew,
        scrollTop: 600,
        clientHeight: 400,
      };
      const context = {
        conversationPanel: panel,
        hasUserScrolled: false,
        isLoadingPrevious: false,
        jumpedAt: 0,
        $route: { query: {} },
        $nextTick: callback => callback(),
        ...MessagesView.methods,
        ...state,
      };
      context.keepLatestInView();
      return panel.scrollTop;
    };

    it('keeps the latest message in view', () => {
      expect(keep({ grew: 140 })).toBe(1140);
    });

    it('leaves the person where they are reading', () => {
      expect(keep({ grew: 140, hasUserScrolled: true })).toBe(600);
      expect(keep({ grew: 140, isLoadingPrevious: true })).toBe(600);
      expect(keep({ grew: 140, jumpedAt: Date.now() })).toBe(600);
      expect(keep({ grew: 140, $route: { query: { messageId: '9' } } })).toBe(
        600
      );
    });

    it('does not skip a text the person opened, longer than the screen', () => {
      expect(keep({ grew: 900, touched: true })).toBe(600);
    });

    it('follows any growth while nobody touched the messages', () => {
      expect(keep({ grew: 900, touched: false })).toBe(1900);
    });
  });

  describe('when the end grows before the scroll is noticed', () => {
    // The panel goes to the end; a photo or a link card opens in the same
    // instant, and only then the browser tells about the scroll.
    const open = ({ grew, movedTo }) => {
      const frames = [];
      vi.stubGlobal('requestAnimationFrame', callback => frames.push(callback));
      const panel = {
        scrollHeight: 1000,
        clientHeight: 400,
        top: 0,
        get scrollTop() {
          return this.top;
        },
        set scrollTop(value) {
          this.top = Math.min(value, this.scrollHeight - this.clientHeight);
        },
      };
      const context = {
        conversationPanel: panel,
        hasUserScrolled: false,
        isLoadingPrevious: false,
        jumpedAt: 0,
        scrollFrameId: null,
        $route: { query: {} },
        $nextTick: callback => callback(),
        ...MessagesView.methods,
        fetchPreviousMessages: vi.fn(),
      };
      context.scrollToLatest();
      panel.scrollHeight += grew;
      if (movedTo !== undefined) panel.scrollTop = movedTo;
      context.handleScroll({ target: panel });
      frames.forEach(run => run());
      context.keepLatestInView();
      vi.unstubAllGlobals();
      return {
        hidden: panel.scrollHeight - panel.scrollTop - panel.clientHeight,
        reading: context.hasUserScrolled,
      };
    };

    it('still ends at the latest message', () => {
      expect(open({ grew: 300 })).toEqual({ hidden: 0, reading: false });
    });

    it('leaves alone a person who scrolled up in that instant', () => {
      expect(open({ grew: 300, movedTo: 200 })).toEqual({
        hidden: 700,
        reading: true,
      });
    });
  });

  describe('when the person goes up to read', () => {
    const reader = state => ({
      conversationPanel: {
        scrollHeight: 3000,
        scrollTop: 2600,
        clientHeight: 400,
      },
      hasUserScrolled: false,
      isLoadingPrevious: false,
      jumpedAt: 0,
      leftAt: 0,
      touchY: null,
      scrollFrameId: null,
      $route: { query: {} },
      $nextTick: callback => callback(),
      ...MessagesView.methods,
      fetchPreviousMessages: vi.fn(),
      scrollToBottom: vi.fn(),
      ...state,
    });

    it('knows it from the first turn of the wheel or move of the finger', () => {
      const wheel = reader();
      wheel.onWheel({ deltaY: -40 });
      expect(wheel.hasUserScrolled).toBe(true);

      const finger = reader();
      finger.onTouchStart({ touches: [{ clientY: 200 }] });
      finger.onTouchMove({ touches: [{ clientY: 230 }] });
      expect(finger.hasUserScrolled).toBe(true);

      const down = reader();
      down.onWheel({ deltaY: 40 });
      expect(down.hasUserScrolled).toBe(false);
    });

    it('does not pull down on a label, a receipt or a new message', () => {
      const context = reader({ hasUserScrolled: true });
      context.onScrollToMessage();
      context.onScrollToMessage({ sentHere: false });
      expect(context.scrollToBottom).not.toHaveBeenCalled();
      expect(context.conversationPanel.scrollTop).toBe(2600);
    });

    it('goes to the end when the person sends a message', () => {
      const context = reader({ hasUserScrolled: true });
      context.conversationPanel.scrollTop = 500;
      context.onScrollToMessage({ sentHere: true });
      expect(context.conversationPanel.scrollTop).toBe(3000);
      expect(context.hasUserScrolled).toBe(false);
    });

    it('stays up a few pixels from the end, and is back at the end', () => {
      const frames = [];
      vi.stubGlobal('requestAnimationFrame', run => frames.push(run));
      const context = reader({ hasUserScrolled: true });
      const scrollTo = top => {
        context.conversationPanel.scrollTop = top;
        context.handleScroll({ target: context.conversationPanel });
        frames.pop()();
        return context.hasUserScrolled;
      };
      expect(scrollTo(2540)).toBe(true);
      expect(scrollTo(2600)).toBe(false);
      vi.unstubAllGlobals();
    });
  });

  it('positions the message panel at its actual scroll end', () => {
    const panel = { scrollHeight: 2400, scrollTop: 300 };
    const context = {
      conversationPanel: panel,
      hasNewMessages: true,
      newMessagesCount: 4,
      hasUserScrolled: true,
      $nextTick: callback => callback(),
    };

    MessagesView.methods.scrollToLatest.call(context);

    expect(panel.scrollTop).toBe(panel.scrollHeight);
    expect(context.hasNewMessages).toBe(false);
    expect(context.newMessagesCount).toBe(0);
    expect(context.hasUserScrolled).toBe(false);
  });

  it('loads every previous message page after the conversation is ready', async () => {
    const currentChat = {
      id: 42,
      dataFetched: true,
      allMessagesLoaded: false,
      messages: [{ id: 300 }],
    };
    const dispatch = vi
      .fn()
      .mockImplementationOnce(async () => {
        currentChat.messages.unshift({ id: 200 });
        return true;
      })
      .mockImplementationOnce(async () => {
        currentChat.messages.unshift({ id: 100 });
        return true;
      })
      .mockImplementationOnce(async () => {
        currentChat.allMessagesLoaded = true;
        return false;
      });

    const context = {
      currentChat,
      conversationPanel: { scrollHeight: 1000, scrollTop: 800 },
      historyLoadPromise: null,
      isLoadingPrevious: false,
      $store: { dispatch },
      $nextTick: callback => {
        callback?.();
        return Promise.resolve();
      },
      setScrollParams() {},
      scrollToLatestOnOpen: vi.fn(),
    };

    await MessagesView.methods.loadAllPreviousMessages.call(context);

    expect(dispatch).toHaveBeenNthCalledWith(1, 'fetchPreviousMessages', {
      conversationId: 42,
      before: 300,
    });
    expect(dispatch).toHaveBeenNthCalledWith(2, 'fetchPreviousMessages', {
      conversationId: 42,
      before: 200,
    });
    expect(dispatch).toHaveBeenNthCalledWith(3, 'fetchPreviousMessages', {
      conversationId: 42,
      before: 100,
    });
    expect(dispatch).toHaveBeenCalledTimes(3);
    expect(context.isLoadingPrevious).toBe(false);
  });

  it('returns to the latest message after older pages finish loading on open', async () => {
    const currentChat = {
      id: 42,
      dataFetched: true,
      allMessagesLoaded: false,
      messages: [{ id: 300 }],
    };
    const context = {
      currentChat,
      conversationPanel: { scrollHeight: 1000, scrollTop: 800 },
      historyLoadPromise: null,
      isLoadingPrevious: false,
      hasUserScrolled: false,
      $route: { query: {} },
      $store: {
        dispatch: vi.fn(async () => {
          currentChat.allMessagesLoaded = true;
          return false;
        }),
      },
      $nextTick: callback => {
        callback?.();
        return Promise.resolve();
      },
      setScrollParams() {},
      scrollToLatestOnOpen: vi.fn(),
    };

    await MessagesView.methods.loadAllPreviousMessages.call(context);

    expect(context.scrollToLatestOnOpen).toHaveBeenCalledOnce();
  });

  it('does not crash while a ready conversation has no message array yet', async () => {
    const dispatch = vi.fn();
    const context = {
      currentChat: { id: 42, dataFetched: true, messages: undefined },
      conversationPanel: { scrollHeight: 1000, scrollTop: 800 },
      historyLoadPromise: null,
      isLoadingPrevious: false,
      $store: { dispatch },
    };

    await MessagesView.methods.loadAllPreviousMessages.call(context);

    expect(dispatch).not.toHaveBeenCalled();
    expect(context.isLoadingPrevious).toBe(false);
  });

  it('deduplicates renderable echoes for API inboxes used by UAZAPI', () => {
    const stub = { id: 20, source_id: 'uazapi-echo', content: '' };
    const renderableEcho = {
      id: 21,
      source_id: 'uazapi-echo',
      content: 'Resposta da IA',
    };

    const messages = MessagesView.computed.getMessages.call({
      currentChat: { messages: [stub, renderableEcho] },
      isAWhatsAppChannel: false,
      isAPIInbox: true,
    });

    expect(messages).toEqual([renderableEcho]);
  });
});
