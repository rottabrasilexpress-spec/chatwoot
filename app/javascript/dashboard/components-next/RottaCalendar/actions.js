import { inject } from 'vue';

// What the pieces of the calendar can do, provided by the page:
// { today, isBusy(key), hire, answer, undo, saveDates, read, open }.
export const CALENDAR = Symbol('rotta-calendar');
export const useCalendarActions = () => inject(CALENDAR);
