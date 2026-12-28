import {getRequest} from '/@/lib/axios.js';

export const localMode = import.meta.env.MODE === 'localhost';

export async function localAvatar(url) {
  const id = url?.split('/').pop();
  if (!/^[0-9a-f]{8}-[0-9a-f-]{27}$/.test(id)) return '';
  return (await getRequest('/localShop/photo/' + id)).data;
}
