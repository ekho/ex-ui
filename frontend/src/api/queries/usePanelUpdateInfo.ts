import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { z } from 'zod';

import { PanelUpdateInfoSchema } from '@/generated/zod';
import { keys } from '@/api/queryKeys';
import { HttpUtil } from '@/utils';

const ReleaseInfoSchema = PanelUpdateInfoSchema.extend({
  channel: z.enum(['stable', 'rc']),
  state: z.enum(['current', 'available', 'ahead', 'empty', 'unavailable', 'dev']),
});
export type PanelUpdateInfo = z.infer<typeof ReleaseInfoSchema>;

const queryKey = keys.server.panelUpdateInfo();

async function fetchInfo(refresh = false) {
  const url = '/panel/api/server/getPanelUpdateInfo';
  const msg = await HttpUtil.get(refresh ? url + '?refresh=true' : url);
  const result = ReleaseInfoSchema.safeParse(msg.obj);
  return msg.success && result.success ? result.data : null;
}

export function usePanelUpdateInfo(enabled = true) {
  const client = useQueryClient();
  const query = useQuery({
    queryKey,
    enabled,
    queryFn: () => fetchInfo(),
    staleTime: 60_000,
    refetchOnWindowFocus: false,
  });
  const check = useMutation({
    mutationFn: async (rc?: boolean) => {
      if (rc !== undefined) {
        const res = await HttpUtil.post('/panel/api/server/setUpdateChannel', { rc });
        if (!res.success) return;
      }
      client.setQueryData(queryKey, await fetchInfo(true));
    },
  });
  return { info: query.data, checking: query.isFetching || check.isPending, check: check.mutate };
}
