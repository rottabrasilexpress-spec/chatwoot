import { deviceOf, isInsideAnotherApp } from '../phoneApp';

const IPHONE =
  'Mozilla/5.0 (iPhone; CPU iPhone OS 18_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.5 Mobile/15E148 Safari/604.1';
const MAC =
  'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.5 Safari/605.1.15';
const ANDROID =
  'Mozilla/5.0 (Linux; Android 15; Pixel 9) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/140.0.0.0 Mobile Safari/537.36';

describe('phoneApp', () => {
  it('tells the phones and the computer apart', () => {
    expect(deviceOf({ userAgent: IPHONE })).toBe('iphone');
    expect(deviceOf({ userAgent: ANDROID })).toBe('android');
    expect(deviceOf({ userAgent: MAC, maxTouchPoints: 0 })).toBe('computer');
  });

  it('knows an iPad, which says it is a Mac', () => {
    expect(deviceOf({ userAgent: MAC, maxTouchPoints: 5 })).toBe('iphone');
  });

  it('notices a link opened inside another app', () => {
    expect(isInsideAnotherApp(IPHONE)).toBe(false);
    expect(isInsideAnotherApp(ANDROID)).toBe(false);
    expect(isInsideAnotherApp(IPHONE.replace(' Safari/604.1', ''))).toBe(true);
    expect(
      isInsideAnotherApp(ANDROID.replace('Pixel 9)', 'Pixel 9; wv)'))
    ).toBe(true);
  });
});
