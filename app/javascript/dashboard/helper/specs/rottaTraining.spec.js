import {
  isRight,
  pagesOf,
  pageToOpen,
  shuffled,
  whyOf,
  withName,
} from '../rottaTraining';
import {
  CHAPTERS,
  chaptersFor,
  EXAM,
} from '../../components-next/RottaTraining/trainingLessons';

const KEYS =
  'welcome journey screen assistant person labels talk documents calendar rules safety exam';
const pages = pagesOf(CHAPTERS);

describe('rottaTraining', () => {
  it('keeps the chapters the server knows, in order', () => {
    expect(CHAPTERS.map(({ key }) => key).join(' ')).toBe(KEYS);
  });

  it('takes out the chapters of what the person cannot use', () => {
    const can = { calendar: false, contract: false, inventory: false };
    const keys = chaptersFor(can).map(({ key }) => key);
    expect(keys).not.toContain('documents');
    expect(keys).not.toContain('calendar');
    expect(chaptersFor({ inventory: true }).map(({ key }) => key)).toContain(
      'documents'
    );
    expect(chaptersFor(null)).toHaveLength(12);
  });

  it('opens where the person stopped', () => {
    expect(pages[pageToOpen(pages, { step: 'talk:1' })].id).toBe('talk:1');
    expect(pageToOpen(pages, {})).toBe(0);
    expect(
      pages[pageToOpen(pages, { step: 'sumiu:9', done: ['welcome'] })].id
    ).toBe('journey:0');
  });

  it('has one right answer and a reason in every question', () => {
    const asked = pages.flatMap(({ block }) =>
      [].concat(block.questions || [], block.cases || [])
    );
    [...asked, ...EXAM].forEach(({ options }) => {
      expect(options.filter(isRight)).toHaveLength(1);
      options.forEach(option => expect(whyOf(option)).toMatch(/[.!?]$/));
    });
    expect(EXAM).toHaveLength(12);
  });

  it('points only at things that are on the screen', () => {
    const fixed = ['label', 'ai', 'contract', 'profile', 'field'];
    pages
      .filter(({ block }) => ['scene', 'hunt'].includes(block.type))
      .forEach(({ block }) => {
        const ids = [...fixed, ...block.parts.map(({ id }) => id)];
        [...(block.steps || []), ...(block.asks || [])].forEach(step =>
          [step.at, ...(step.show || []), ...(step.hide || [])].forEach(id =>
            expect(ids).toContain(id)
          )
        );
      });
  });

  it('writes the name, and does without it', () => {
    expect(withName('Oi na Rotta, {name}!', 'Lia')).toBe('Oi na Rotta, Lia!');
    expect(withName('Oi na Rotta, {name}!', '')).toBe('Oi na Rotta!');
    expect(withName('São {questions} perguntas', 'Lia', 12)).toBe(
      'São 12 perguntas'
    );
  });

  it('shuffles the same way for the same person', () => {
    const list = [1, 2, 3, 4, 5, 6];
    expect(shuffled(list, 9)).toEqual(shuffled(list, 9));
    expect([...shuffled(list, 9)].sort()).toEqual(list);
  });
});
