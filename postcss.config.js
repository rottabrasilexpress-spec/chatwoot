/* eslint-disable */
module.exports = {
  plugins: [
    require('postcss-preset-env')({
      autoprefixer: {
        flexbox: 'no-2009',
      },
      stage: 3,
      // Every browser that runs the app knows var(). The copy with the value
      // written out tripled the size of each icon in the CSS.
      features: { 'custom-properties': false },
    }),
    require('postcss-import'),
    require('tailwindcss'),
    require('autoprefixer'),
  ],
};
