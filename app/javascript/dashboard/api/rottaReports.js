/* global axios */
import ApiClient from './ApiClient';

// "Relatar problema". The files go from the browser straight to Supabase: this
// server only gives the link for each one.
class RottaReportsAPI extends ApiClient {
  constructor() {
    super('rotta_reports', { accountScoped: true });
  }

  list(everyone) {
    return axios.get(this.url, { params: { everyone: everyone || undefined } });
  }

  unseen() {
    return axios.get(`${this.url}/unseen`);
  }

  answer(id, changes) {
    return axios.patch(`${this.url}/${id}`, changes);
  }

  seen() {
    return axios.post(`${this.url}/seen`);
  }

  async upload(file, onProgress) {
    const { data } = await axios.post(`${this.url}/upload`, {
      name: file.name,
      type: file.type,
      size: file.size,
    });
    // Without axios: the keys of the chat are not for another address.
    await new Promise((resolve, reject) => {
      const request = new XMLHttpRequest();
      request.open('PUT', data.url);
      request.setRequestHeader('Content-Type', file.type);
      request.upload.onprogress = ({ loaded, total }) =>
        onProgress(total ? loaded / total : 0);
      request.onload = () =>
        request.status < 300 ? resolve() : reject(new Error('upload'));
      request.onerror = () => reject(new Error('upload'));
      request.send(file);
    });
    return data.path;
  }
}

export default new RottaReportsAPI();
