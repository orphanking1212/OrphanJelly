export type VideoState = 'buffering' | 'playing' | 'paused' | 'finished' | 'error';
export type VideoHandle = { play(): void; pause(): void; seek(sec: number): void; position(): number; duration(): number };
export type VideoProps = {
  /** hls is a stream converted by the server, file the original. */
  url: string; kind: 'hls' | 'file'; start: number;
  onState(state: VideoState, reason?: string): void;
  handle: { current: VideoHandle | null };
};
