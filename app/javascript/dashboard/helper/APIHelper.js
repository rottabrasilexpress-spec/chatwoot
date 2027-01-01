import { emitter } from 'shared/helpers/mitt';
import Auth from '../api/auth';

// What a person of the team may not do is explained by the server, whatever
// button asked. Readings stay quiet: nobody clicked them.
const parseErrorCode = error => {
  const { data } = error?.response || {};
  if (data?.code === 'rotta_team' && error.config?.method !== 'get')
    emitter.emit('newToastMessage', { message: data.error });
  return Promise.reject(error);
};

export default axios => {
  const { apiHost = '' } = window.chatwootConfig || {};
  const wootApi = axios.create({ baseURL: `${apiHost}/` });
  // Add Auth Headers to requests if logged in
  if (Auth.hasAuthCookie()) {
    const {
      'access-token': accessToken,
      'token-type': tokenType,
      client,
      expiry,
      uid,
    } = Auth.getAuthData();
    Object.assign(wootApi.defaults.headers.common, {
      'access-token': accessToken,
      'token-type': tokenType,
      client,
      expiry,
      uid,
    });
  }
  // Response parsing interceptor
  wootApi.interceptors.response.use(
    response => response,
    error => parseErrorCode(error)
  );
  return wootApi;
};
