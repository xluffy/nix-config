/**
 * Word provider: answers the composer immediately from a cache and asks the
 * engine in the background. One request runs at a time. The newest request
 * waits. While a request runs, the provider shows the rest of the last shown
 * word if the user types through it.
 */

const CACHE_LIMIT = 256;

export type Complete = (before: string, prefix: string) => Promise<string | null>;

interface Query {
	key: string;
	before: string;
	prefix: string;
}

export class WordProvider {
	/** Called after an answer arrives, so the composer can draw again. */
	onUpdate?: () => void;
	#complete: Complete;
	#cache = new Map<string, string | null>();
	#active?: string;
	#queued?: Query;
	#generation = 0;
	#last?: { before: string; word: string };

	constructor(complete: Complete) {
		this.#complete = complete;
	}

	/** The ghost text for this word, or null. Never waits. */
	get(before: string, prefix: string): string | null {
		const key = `${prefix}\0${before}`;
		if (this.#cache.has(key)) {
			const suffix = this.#cache.get(key) ?? null;
			if (suffix) this.#last = { before, word: prefix + suffix };
			return suffix;
		}
		if (key !== this.#active && key !== this.#queued?.key) {
			const query = { key, before, prefix };
			if (this.#active === undefined) this.#run(query);
			else this.#queued = query;
		}
		const last = this.#last;
		if (!last || last.before !== before || last.word.length <= prefix.length || !last.word.startsWith(prefix)) return null;
		return last.word.slice(prefix.length);
	}

	/** Drops every answer, for example after the engine changes. */
	reset(): void {
		this.#generation++;
		this.#cache.clear();
		this.#active = undefined;
		this.#queued = undefined;
		this.#last = undefined;
	}

	#run(query: Query): void {
		const generation = this.#generation;
		this.#active = query.key;
		this.#complete(query.before, query.prefix)
			.catch(() => null)
			.then(suffix => {
				if (generation !== this.#generation) return;
				if (this.#cache.size >= CACHE_LIMIT) this.#cache.clear();
				this.#cache.set(query.key, suffix);
				this.#active = undefined;
				const next = this.#queued;
				this.#queued = undefined;
				if (next && !this.#cache.has(next.key)) this.#run(next);
				this.onUpdate?.();
			});
	}
}
