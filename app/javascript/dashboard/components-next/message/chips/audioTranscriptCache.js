// Transcripts made on demand for this session, keyed by attachment. Kept
// outside the component so a message that scrolls out of the virtual list
// and back keeps its text instead of being transcribed (and billed) again.
export const transcriptCache = new Map();
