// One file for the conversation screen. Rollup would cut what it shares with
// the settings screens into more than a hundred small files, and each one is a
// request on the first visit after every deploy.
type ModuleInfo = {
  isEntry: boolean;
  importedIds: readonly string[];
  dynamicallyImportedIds: readonly string[];
};
type Graph = {
  getModuleIds: () => Iterable<string>;
  getModuleInfo: (id: string) => ModuleInfo | null;
};

const DASHBOARD = '/entrypoints/dashboard.js';
const CONVERSATION = '/conversation/ConversationView.vue';

const reachable = (start: string[], graph: Graph, withLazy: boolean) => {
  const found = new Set(start);
  found.forEach(id => {
    const info = graph.getModuleInfo(id);
    if (!info) return;
    info.importedIds.forEach(child => found.add(child));
    if (withLazy) info.dynamicallyImportedIds.forEach(child => found.add(child));
  });
  return found;
};

export const conversationChunk = () => {
  let members: Set<string> | null = null;

  const findMembers = (graph: Graph) => {
    const ids = [...graph.getModuleIds()];
    const screen = ids.filter(id => id.endsWith(CONVERSATION));
    const entries = ids.filter(id => graph.getModuleInfo(id)?.isEntry);
    const isDashboard = (id: string) => id.endsWith(DASHBOARD);

    const found = reachable(screen, graph, false);
    // The shell already has these.
    reachable(entries.filter(isDashboard), graph, false).forEach(id =>
      found.delete(id)
    );
    // The widget, the login and the other pages must never pull this file in.
    reachable(
      entries.filter(id => !isDashboard(id)),
      graph,
      true
    ).forEach(id => found.delete(id));
    return found;
  };

  return (id: string, graph: Graph) => {
    members ??= findMembers(graph);
    return members.has(id) ? 'conversation' : undefined;
  };
};
