import { reactive } from 'vue';

// "Novidades": the window with everything that changed, and the update being
// shown again on the screen from it.
export const newsWindow = reactive({ open: false, replay: null });

export const openNews = () => {
  newsWindow.open = true;
};
export const closeNews = () => {
  newsWindow.open = false;
};
// The window steps aside while the update is shown, and comes back after it.
export const replayNews = id => {
  newsWindow.open = false;
  newsWindow.replay = id;
};
export const endReplay = () => {
  newsWindow.replay = null;
  newsWindow.open = true;
};
