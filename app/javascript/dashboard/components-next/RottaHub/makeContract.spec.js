import { canMakeContract, contractDocuments } from './makeContract';

describe('makeContract', () => {
  const cnh = {
    id: 1,
    fileType: 'image',
    extension: 'jpeg',
    contentType: 'image/jpeg',
    fileSize: 350000,
    dataUrl: 'https://x/rails/cnh%20frente.jpeg?x=1',
  };
  const pdf = {
    id: 2,
    fileType: 'file',
    extension: 'pdf',
    fileSize: 1200000,
    dataUrl: 'https://x/doc.pdf',
  };

  it('aceita foto e PDF do cliente', () => {
    expect(contractDocuments([cnh, pdf])).toEqual([
      { id: 1, name: 'cnh frente.jpeg', size: 350000, isPdf: false },
      { id: 2, name: 'doc.pdf', size: 1200000, isPdf: true },
    ]);
  });

  it('ignora áudio, vídeo, planilha e arquivo acima de 20 MB', () => {
    expect(
      contractDocuments([
        { id: 3, fileType: 'audio', extension: 'ogg', fileSize: 10 },
        { id: 4, fileType: 'video', extension: 'mp4', fileSize: 10 },
        { id: 5, fileType: 'file', extension: 'xlsx', fileSize: 10 },
        { ...pdf, id: 6, fileSize: 21 * 1024 * 1024 },
        {
          id: 7,
          fileType: 'image',
          extension: 'heic',
          contentType: 'image/heic',
          fileSize: 10,
        },
      ])
    ).toEqual([]);
  });

  it('aceita o formato snake_case do servidor', () => {
    expect(
      contractDocuments([
        {
          id: 8,
          file_type: 'image',
          content_type: 'image/png',
          file_size: 5,
          data_url: 'https://x/a.png',
        },
      ])
    ).toHaveLength(1);
  });

  it('só aparece em mensagem recebida com documento', () => {
    expect(canMakeContract({ incoming: true, attachments: [cnh] })).toBe(true);
    expect(canMakeContract({ incoming: false, attachments: [cnh] })).toBe(
      false
    );
    expect(canMakeContract({ incoming: true, attachments: [] })).toBe(false);
    expect(canMakeContract({ incoming: true, attachments: null })).toBe(false);
  });
});
