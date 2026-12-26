// Whether a message is on the screen, waiting for it a few seconds: a long
// conversation brings its old messages little by little.
export const messageOnScreen = async messageId => {
  const find = () => document.getElementById(`message${messageId}`);
  for (let tries = 0; !find() && tries < 24; tries += 1) {
    // eslint-disable-next-line no-await-in-loop
    await new Promise(resolve => {
      setTimeout(resolve, 250);
    });
  }
  return Boolean(find());
};
