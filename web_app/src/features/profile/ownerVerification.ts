import type { AxiosInstance } from 'axios';

export async function submitOwnerVerification(client: Pick<AxiosInstance, 'post'>, version: string, files: File[]) {
  const body = new FormData();
  body.append('kind', 'identity');
  body.append('consent', '1');
  body.append('consent_version', version);
  files.forEach(file => body.append('documents[]', file));
  // Override the shared JSON default so evidence remains binary multipart data.
  await client.post('/marketplace/verifications', body, { headers: { 'Content-Type': 'multipart/form-data' } });
}
