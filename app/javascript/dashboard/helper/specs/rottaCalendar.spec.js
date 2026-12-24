import {
  addDays,
  allNeeds,
  canUndo,
  countsFor,
  crewOf,
  crewState,
  crewText,
  dateRange,
  doneReason,
  eventsOf,
  eventsOn,
  evidence,
  fitWeek,
  groupLog,
  lastDay,
  longDay,
  monthWeeks,
  movedDates,
  oldestKept,
  onTheRoad,
  relativeDay,
  searchMoves,
  shiftMonth,
  shortDay,
  shownDates,
  tidyMove,
  tripBars,
  tripProgress,
  tripStatus,
  weekLines,
} from '../rottaCalendar';

const TODAY = '2026-12-23';
const none = { count: 0, status: 'none' };
const move = (id, starts, delivery, extra = {}) => ({
  id,
  name: `Cliente ${id}`,
  stage: 'closed',
  starts_on: starts,
  ends_on: null,
  delivery_on: delivery,
  delivery_source: delivery ? 'chat' : null,
  origin: 'Contagem - MG',
  destination: 'Irecê - BA',
  helpers: { origin: none, destination: none },
  requests: [],
  log: [],
  ...extra,
});

describe('rottaCalendar', () => {
  it('builds the weeks of a month from Sunday to Saturday', () => {
    const december = monthWeeks('2026-12');
    expect(december).toHaveLength(5);
    expect(december[0][0]).toBe('2026-11-29');
    expect(december[4][6]).toBe('2027-01-02');
    expect(monthWeeks('2026-02')).toHaveLength(4);
    expect(monthWeeks('2027-01')).toHaveLength(6);
  });

  it('walks through days and months without slipping', () => {
    expect(addDays('2026-12-31', 1)).toBe('2027-01-01');
    expect(addDays('2028-02-28', 1)).toBe('2028-02-29');
    expect(shiftMonth('2026-12', 1)).toBe('2027-01');
    expect(shiftMonth('2027-01', -1)).toBe('2026-12');
    expect(lastDay('2027-02')).toBe('2027-02-28');
  });

  it('writes days the way people say them', () => {
    expect(shortDay('2026-12-27', TODAY)).toBe('dom, 27/12');
    expect(shortDay('2027-01-09', TODAY)).toBe('sáb, 09/01/27');
    expect(longDay('2027-01-09', TODAY)).toBe('9 de janeiro de 2027');
    expect(relativeDay('2026-12-24', TODAY)).toBe('amanhã');
    expect(relativeDay('2026-12-20', TODAY)).toBe('há 3 dias');
    expect(dateRange('2026-12-27', '2026-12-29', TODAY)).toBe(
      'dom, 27/12 a ter, 29/12'
    );
    expect(dateRange(null)).toBe('sem data');
  });

  it('draws a pickup window as one bar and packs the others around it', () => {
    const events = [
      move(1, '2026-12-28', '2026-12-31', { ends_on: '2026-12-30' }),
      move(2, '2026-12-28', '2026-12-29'),
      move(3, '2026-12-31', '2027-01-05'),
    ].flatMap(eventsOf);
    const week = monthWeeks('2026-12')[4];
    const { segments, lines } = weekLines(events, week);
    const bar = segments.find(({ key }) => key === '1-pickup');
    expect([bar.from, bar.to, bar.line]).toEqual([1, 3, 0]);
    // Client 3 takes the first line, free again after the window.
    expect(segments.find(({ key }) => key === '3-pickup').line).toBe(0);
    expect(lines).toBe(2);
    expect(segments.some(({ key }) => key === '3-delivery')).toBe(false);
  });

  it('hides what does not fit and counts it on each day', () => {
    const events = [1, 2, 3, 4].flatMap(id =>
      eventsOf(move(id, '2026-12-28', null))
    );
    const layout = weekLines(events, monthWeeks('2026-12')[4]);
    expect(fitWeek(layout, 4).hidden).toEqual([0, 0, 0, 0, 0, 0, 0]);
    const tight = fitWeek(layout, 3);
    expect(tight.shown).toHaveLength(2);
    expect(tight.hidden[1]).toBe(2);
  });

  it('lists a day with pickups first, and who is on the road', () => {
    const moves = [
      move(1, '2026-12-20', '2026-12-28'),
      move(2, '2026-12-28', '2026-12-31'),
    ];
    const day = eventsOn(moves.flatMap(eventsOf), '2026-12-28');
    expect(day.map(({ key }) => key)).toEqual(['2-pickup', '1-delivery']);
    expect(onTheRoad(moves, '2026-12-23').map(({ id }) => id)).toEqual([1]);
    expect(onTheRoad(moves, '2026-12-28')).toEqual([]);
  });

  it('only asks for helpers while there is time', () => {
    const helpers = {
      origin: { count: 2, status: 'pending' },
      destination: none,
    };
    expect(
      crewState(move(1, '2026-12-27', null, { helpers }), 'origin', TODAY)
    ).toBe('pending');
    expect(
      crewState(move(1, '2026-12-22', null, { helpers }), 'origin', TODAY)
    ).toBe('past');
    // Still inside the pickup window.
    expect(
      crewState(
        move(1, '2026-12-22', null, { helpers, ends_on: '2026-12-24' }),
        'origin',
        TODAY
      )
    ).toBe('pending');
  });

  it('puts what waits for a person in order', () => {
    const helpers = {
      origin: { count: 2, status: 'pending' },
      destination: none,
    };
    const request = { kind: 'delivery', date: '2027-01-12', message_id: 5 };
    const needs = allNeeds(
      [
        move(1, '2026-12-30', '2027-01-03', { helpers }),
        move(2, '2026-12-27', null),
        move(3, '2027-01-08', '2027-01-10', { requests: [request] }),
        move(4, '2026-12-27', null, { stage: 'finished' }),
      ],
      TODAY
    );
    expect(needs.map(({ key }) => key)).toEqual([
      '3-request-delivery',
      '2-delivery',
      '1-helper-origin',
    ]);
  });

  it('counts the period for the chips', () => {
    const helpers = {
      origin: { count: 1, status: 'pending' },
      destination: none,
    };
    const events = [
      move(1, '2026-12-27', '2027-01-02', { helpers }),
      move(2, '2026-12-28', null),
    ].flatMap(eventsOf);
    expect(countsFor(events, '2026-12-01', '2026-12-31', TODAY)).toEqual({
      pickup: 2,
      delivery: 0,
      crew: 1,
      dates: 1,
      done: 0,
    });
  });

  it('leaves what is over out of what is left to do', () => {
    const done = { pickup: true, delivery: true };
    const events = [
      move(1, '2026-12-08', '2026-12-13', {
        stage: 'finished',
        over: true,
        done,
      }),
      move(2, '2026-12-08', '2026-12-13'),
    ].flatMap(eventsOf);
    // Client 2 is only asked about the delivery: it answers for both.
    expect(countsFor(events, '2026-12-01', '2026-12-31', TODAY)).toEqual({
      pickup: 1,
      delivery: 1,
      crew: 0,
      dates: 1,
      done: 2,
    });
    expect(eventsOn(events, '2026-12-13').map(({ id }) => id)).toEqual([2, 1]);
  });

  it('asks for the fitter with the furniture by name', () => {
    const fitters = {
      origin: { items: ['Guarda-roupa', 'Cama'], status: 'pending' },
      destination: { items: ['Cama'], status: 'hired' },
    };
    const helpers = {
      origin: { count: 1, status: 'pending' },
      destination: none,
    };
    const one = move(1, '2026-12-27', '2026-12-30', { fitters, helpers });
    const [pickup, delivery] = eventsOf(one);
    expect(crewOf(pickup, TODAY).map(crewText)).toEqual([
      '1 ajudante',
      'montador para desmontar 2 móveis',
    ]);
    expect(crewOf(delivery, TODAY).map(({ state }) => state)).toEqual([
      'hired',
    ]);
    expect(allNeeds([one], TODAY).map(({ key }) => key)).toEqual([
      '1-helper-origin',
      '1-fitter-origin',
    ]);
  });

  it('tells where the trip is', () => {
    expect(tripStatus(move(1, '2026-12-27', null), TODAY).text).toBe(
      'Coleta em 4 dias'
    );
    expect(tripStatus(move(1, TODAY, '2026-12-28'), TODAY).text).toBe(
      'Coleta hoje'
    );
    expect(tripStatus(move(1, '2026-12-21', '2026-12-25'), TODAY).text).toBe(
      'Na estrada, chega em 2 dias'
    );
    expect(tripStatus(move(1, '2026-12-21', null), TODAY).key).toBe('open');
    expect(tripStatus(move(1, '2026-12-10', '2026-12-14'), TODAY).text).toBe(
      'Entrega era seg, 14/12'
    );
    const finished = { stage: 'finished' };
    expect(
      tripStatus(
        move(1, '2026-12-01', null, { ...finished, over: true }),
        TODAY
      ).text
    ).toBe('Concluída');
    // Finalizados before the delivery day: still on the road.
    expect(
      tripStatus(
        move(1, '2026-12-20', '2026-12-25', {
          ...finished,
          done: { pickup: true },
        }),
        TODAY
      ).key
    ).toBe('road');
    expect(tripProgress(move(1, '2026-12-21', '2026-12-25'), TODAY)).toBe(0.5);
    expect(tripProgress(move(1, '2026-12-21', TODAY), TODAY)).toBe(1);
    expect(tripProgress(move(1, TODAY, TODAY), '2026-12-24')).toBe(1);
  });

  it('shows what already happened, whatever the day says', () => {
    const done = { pickup: true, delivery: false };
    const loaded = move(1, TODAY, '2026-12-28', { done });
    expect(tripStatus(loaded, TODAY).text).toBe('Coletado, chega em 5 dias');
    expect(tripStatus({ ...loaded, delivery_on: null }, TODAY).text).toBe(
      'Coletado, sem data de entrega'
    );
    expect(eventsOf(loaded).map(event => event.done)).toEqual([true, false]);
    // Collected and on the road is not over: no X.
    expect(eventsOf(loaded).map(event => event.over)).toEqual([false, false]);
    const delivered = { over: true, done: { pickup: true, delivery: true } };
    expect(
      tripStatus(move(1, '2026-12-19', TODAY, delivered), TODAY).text
    ).toBe('Entregue hoje');
    expect(
      tripStatus(move(1, '2026-12-19', '2026-12-22', delivered), TODAY).text
    ).toBe('Entregue ter, 22/12');
  });

  it('tells how it knows that it happened', () => {
    const one = extra => move(1, '2026-12-19', '2026-12-22', extra);
    const quote = 'Já foi descarregado';
    expect(
      doneReason(
        one({ proof: { delivery: { quote, said_by: 'Caio', audio: true } } }),
        'delivery'
      )
    ).toEqual({ text: 'A IA ouviu Caio dizer num áudio', quote });
    expect(
      doneReason(one({ proof: { pickup: { by: 'Kelvin' } } }), 'pickup').text
    ).toBe('Marcado por Kelvin');
    expect(
      doneReason(one({ done_by: { delivery: 'label' } }), 'delivery').text
    ).toBe('Cliente com a etiqueta Finalizados');
    expect(doneReason(one(), 'pickup').text).toBe('');
  });

  it('does not ask for helpers of what is over', () => {
    const helpers = {
      origin: { count: 2, status: 'pending' },
      destination: none,
    };
    const waiting = move(1, TODAY, '2026-12-28', { helpers });
    expect(crewState(waiting, 'origin', TODAY)).toBe('pending');
    const done = { pickup: true, delivery: false };
    expect(crewState({ ...waiting, done }, 'origin', TODAY)).toBe('past');
    expect(allNeeds([{ ...waiting, done }], TODAY)).toEqual([]);
  });

  it('says where the AI got the day from', () => {
    expect(evidence({})).toBe('A IA leu na conversa');
    expect(evidence({ audio: true })).toBe('A IA ouviu num áudio');
    expect(evidence({ said_by: 'cliente' })).toBe(
      'A IA leu o que o cliente escreveu'
    );
    expect(evidence({ said_by: 'cliente', audio: true })).toBe(
      'A IA ouviu o cliente dizer num áudio'
    );
    expect(evidence({ said_by: 'Kelvin', audio: true })).toBe(
      'A IA ouviu Kelvin dizer num áudio'
    );
  });

  it('draws each trip as pickup, road and delivery', () => {
    const bars = (...args) =>
      tripBars(move(...args), '2026-12-01', '2026-12-31').map(
        ({ kind, from, to }) => [kind, from, to]
      );
    expect(bars(1, '2026-12-28', '2026-12-31')).toEqual([
      ['pickup', 27, 27],
      ['road', 28, 29],
      ['delivery', 30, 30],
    ]);
    // Next day delivery has no road, and the same day is one bar only.
    expect(bars(1, '2026-12-23', '2026-12-24')).toEqual([
      ['pickup', 22, 22],
      ['delivery', 23, 23],
    ]);
    expect(bars(1, '2026-12-23', '2026-12-23')).toEqual([['both', 22, 22]]);
    // Cut at the end of the month, and open when nobody set the delivery.
    expect(bars(1, '2026-12-30', '2027-01-04')).toEqual([
      ['pickup', 29, 29],
      ['road', 30, 30],
    ]);
    expect(bars(1, '2026-12-10', null)[1]).toEqual(['open', 10, 13]);
  });

  it('finds clients without accents, the next ones first', () => {
    const moves = [
      move(1, '2026-11-01', '2026-11-04', { name: 'José Antigo' }),
      move(2, '2027-01-10', null, { name: 'Jose Novo' }),
      move(3, '2026-12-27', null, { name: 'Ana' }),
    ];
    expect(searchMoves(moves, 'jose', TODAY).map(({ id }) => id)).toEqual([
      2, 1,
    ]);
    expect(searchMoves(moves, 'irece ana', TODAY).map(({ id }) => id)).toEqual([
      3,
    ]);
    expect(searchMoves(moves, '  ', TODAY)).toEqual([]);
  });

  it('groups the history and only undoes the date in force', () => {
    const at = '2026-12-23T12:00:00-03:00';
    const log = [
      {
        id: 'a',
        at,
        kind: 'pickup',
        from: '2027-01-10',
        to: '2027-01-20',
        source: 'ai',
        by: 'Kelvin',
      },
      {
        id: 'b',
        at,
        kind: 'delivery',
        from: '2027-01-15',
        to: '2027-01-25',
        source: 'ai',
        by: 'Kelvin',
      },
      {
        id: 'c',
        at: '2026-12-20T09:00:00-03:00',
        kind: 'pickup',
        from: '2027-01-08',
        to: '2027-01-10',
        source: 'person',
      },
    ];
    const groups = groupLog(log);
    expect(groups.map(({ entries }) => entries.length)).toEqual([2, 1]);
    const now = move(1, '2027-01-20', '2027-01-25', { log });
    expect(canUndo(now, groups[0])).toBe(true);
    expect(canUndo(now, groups[1])).toBe(false);
    expect(canUndo({ ...now, delivery_on: '2027-01-26' }, groups[0])).toBe(
      false
    );
    expect(canUndo(now, { ...groups[0], source: 'hub' })).toBe(false);
  });

  it('keeps the length of the window and the trip when a pickup is dragged', () => {
    const wide = move(1, '2027-01-10', '2027-01-15', { ends_on: '2027-01-12' });
    expect(movedDates(wide, 'pickup', '2027-01-09')).toEqual({
      starts_on: '2027-01-09',
      ends_on: '2027-01-11',
      delivery_on: '2027-01-15',
    });
    expect(movedDates(wide, 'pickup', '2027-01-14').delivery_on).toBe(
      '2027-01-19'
    );
    expect(movedDates(wide, 'delivery', '2027-01-20')).toEqual({
      starts_on: '2027-01-10',
      ends_on: '2027-01-12',
      delivery_on: '2027-01-20',
    });
  });

  it('does not claim a delivery the chat never saved', () => {
    const fromContract = move(1, '2027-01-10', '2027-01-15', {
      delivery_source: 'contract',
    });
    expect(shownDates(fromContract).delivery_on).toBe('');
    expect(shownDates(move(1, '2027-01-10', '2027-01-15')).delivery_on).toBe(
      '2027-01-15'
    );
  });
});

describe('oldestKept', () => {
  it('is two months back, also when that month is shorter', () => {
    expect(oldestKept(TODAY)).toBe('2026-10-23');
    expect(oldestKept('2027-01-05')).toBe('2026-11-05');
    expect(oldestKept('2027-04-30')).toBe('2027-02-28');
  });
});

describe('tidyMove', () => {
  const place = (origin, address) => {
    const tidy = tidyMove({ origin, origin_address: address });
    return [tidy.origin, tidy.origin_address, tidy.origin_full];
  };

  it('shows only the city and the state, whatever the profile holds', () => {
    const street =
      'rua toribio arroyo valero, 960, apto 13, jardim ouro verde, sao jose do rio preto/sp';
    expect(place('João Pessoa/PB', '')).toEqual([
      'João Pessoa - PB',
      '',
      'João Pessoa/PB',
    ]);
    expect(place('Lauro de Freitas (BA)', 'Rua A, 10')).toEqual([
      'Lauro de Freitas - BA',
      'Rua A, 10',
      'Rua A, 10',
    ]);
    expect(place(street, '')).toEqual([
      'Sao Jose do Rio Preto - SP',
      street,
      street,
    ]);
  });

  it('keeps the neighbourhood and looks for the state in the address', () => {
    expect(place('Penha de França, São Paulo/SP', '').slice(0, 2)).toEqual([
      'São Paulo - SP',
      'Penha de França, São Paulo/SP',
    ]);
    expect(place('Caraguatatuba', 'Rua B, 5, Caraguatatuba - SP')[0]).toBe(
      'Caraguatatuba - SP'
    );
    expect(place('', '')).toEqual(['', '', '']);
  });
});

describe('finished moves without a delivery day', () => {
  const finished = (starts, done) =>
    move(9, starts, null, { stage: 'finished', delivery_source: null, done });

  it('never ask for the day', () => {
    const collected = finished('2026-12-20', { pickup: true });
    expect(tripStatus({ ...collected, over: true }, TODAY).key).toBe('done');
    expect(allNeeds([collected], TODAY)).toEqual([]);
    expect(
      tripBars(finished('2026-12-20'), '2026-12-01', '2026-12-31').map(
        ({ kind }) => kind
      )
    ).toEqual(['pickup']);
  });
});
