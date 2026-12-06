// Phones and tablets: a finger is the main pointer and nothing hovers.
// Used where desktop behaviour gets in the way on touch screens, such as
// focusing the reply box on its own, which pops the keyboard up over the
// conversation.
const TOUCH_QUERY = '(hover: none) and (pointer: coarse)';

export const isTouchScreen = (win = window) =>
  Boolean(win?.matchMedia?.(TOUCH_QUERY).matches);
