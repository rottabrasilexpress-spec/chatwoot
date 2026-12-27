import ReplyBox from '../ReplyBox.vue';

const pdf = (sentAt, name = 'Orcamento-Rotta-Marina-22-12.pdf') =>
  new File(['mesmo tamanho'], name, {
    type: 'application/pdf',
    lastModified: new Date(sentAt).getTime(),
  });
const field = () => {
  const box = {
    currentChat: { id: 5 },
    message: '',
    isPrivate: false,
    isEditorDisabled: false,
    showFileUpload: true,
    attachedFiles: [],
    onFileUpload: file => box.attachedFiles.push({ resource: file }),
  };
  return box;
};
const attach = (box, file, conversationId = 5) => {
  const request = { conversationId, file, state: '' };
  ReplyBox.methods.attachToReply.call(box, request);
  return request.state;
};

describe('ReplyBox: PDF of a quote', () => {
  it('takes the same quote only once', () => {
    const box = field();
    expect(attach(box, pdf('2026-12-22T16:19:00Z'))).toBe('attached');
    expect(attach(box, pdf('2026-12-22T16:19:00Z'))).toBe('repeated');
    expect(box.attachedFiles).toHaveLength(1);
  });

  it('takes two quotes of the same day, with the same name and size', () => {
    const box = field();
    attach(box, pdf('2026-12-22T16:19:00Z'));
    expect(attach(box, pdf('2026-12-22T16:35:00Z'))).toBe('attached');
    expect(box.attachedFiles).toHaveLength(2);
  });

  it('never takes a file of another conversation', () => {
    const box = field();
    expect(attach(box, pdf('2026-12-22T16:19:00Z'), 6)).toBe('');
    expect(box.attachedFiles).toHaveLength(0);
  });
});
