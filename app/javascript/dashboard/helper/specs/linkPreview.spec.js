import RottaHubAPI from 'dashboard/api/rottaHub';
import {
  clearLinkPreviewCache,
  firstLink,
  linkHost,
  loadLinkPreview,
} from '../linkPreview';

vi.mock('dashboard/api/rottaHub', () => ({
  default: { linkPreview: vi.fn(), linkPreviewImage: vi.fn() },
}));

describe('firstLink', () => {
  it('finds the first web link and drops the sentence punctuation', () => {
    expect(firstLink('Veja https://rotta.com.br/frete. Obrigado')).toBe(
      'https://rotta.com.br/frete'
    );
    expect(firstLink('(link: https://g.co/x)')).toBe('https://g.co/x');
    expect(firstLink('*https://site.com/a*')).toBe('https://site.com/a');
  });

  it('keeps a bracket that belongs to the link', () => {
    expect(firstLink('https://pt.wikipedia.org/wiki/Mudan%C3%A7a_(x)')).toBe(
      'https://pt.wikipedia.org/wiki/Mudan%C3%A7a_(x)'
    );
  });

  it('ignores text without a real web address', () => {
    expect(firstLink('sem link aqui')).toBe('');
    expect(firstLink('ftp://arquivo.com/a')).toBe('');
    expect(firstLink('http://localhost')).toBe('');
    expect(firstLink('')).toBe('');
  });

  it('names the site without www', () => {
    expect(linkHost('https://www.youtube.com/watch?v=1')).toBe('youtube.com');
  });
});

describe('loadLinkPreview', () => {
  beforeEach(() => {
    vi.clearAllMocks();
    clearLinkPreviewCache();
    global.URL.createObjectURL = vi.fn(() => 'blob:picture');
  });

  it('asks once per link and attaches the picture', async () => {
    RottaHubAPI.linkPreview.mockResolvedValue({
      status: 200,
      data: { title: 'Frete', site: 'rotta.com.br', has_image: true },
    });
    RottaHubAPI.linkPreviewImage.mockResolvedValue({
      data: new Blob(['x'], { type: 'image/png' }),
    });
    const [first, second] = await Promise.all([
      loadLinkPreview('https://rotta.com.br'),
      loadLinkPreview('https://rotta.com.br'),
    ]);
    expect(RottaHubAPI.linkPreview).toHaveBeenCalledTimes(1);
    expect(first).toBe(second);
    expect(first).toMatchObject({ title: 'Frete', image: 'blob:picture' });
  });

  it('shows nothing when the page has no preview', async () => {
    RottaHubAPI.linkPreview.mockResolvedValue({ status: 204, data: '' });
    expect(await loadLinkPreview('https://a.com')).toBeNull();
    expect(RottaHubAPI.linkPreviewImage).not.toHaveBeenCalled();
  });

  it('keeps the text when the picture fails', async () => {
    RottaHubAPI.linkPreview.mockResolvedValue({
      status: 200,
      data: { title: 'Só texto', has_image: true },
    });
    RottaHubAPI.linkPreviewImage.mockRejectedValue(new Error('404'));
    expect(await loadLinkPreview('https://b.com')).toMatchObject({
      title: 'Só texto',
      image: '',
    });
  });

  it('tries again after a network error', async () => {
    RottaHubAPI.linkPreview.mockRejectedValueOnce(new Error('offline'));
    expect(await loadLinkPreview('https://c.com')).toBeNull();
    RottaHubAPI.linkPreview.mockResolvedValueOnce({
      status: 200,
      data: { title: 'Voltou', has_image: false },
    });
    expect(await loadLinkPreview('https://c.com')).toMatchObject({
      title: 'Voltou',
    });
  });
});
