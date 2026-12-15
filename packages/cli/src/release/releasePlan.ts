// The release rules, pure: the next version and the release notes come from the Conventional Commit subjects since the
// last release tag. PRs are squash-merged, so the PR title is the subject, with ` (#N)` appended.

const TYPES = ['feat', 'fix', 'perf', 'refactor', 'docs', 'test', 'build', 'ci', 'chore', 'style'];

const SUBJECT = new RegExp(`^(${TYPES.join('|')})(?:\\([^()\\s]+\\))?(!)?: (\\S.*)$`);
const PULL_REQUEST_SUFFIX = / \(#(\d+)\)$/;
const RELEASE_TAG = /^v(\d+)\.(\d+)\.(\d+)$/;

const GROUP_TITLES: Record<ChangeGroupKind, string> = {
    breaking: 'Breaking changes',
    features: 'Features',
    fixes: 'Fixes',
    performance: 'Performance',
};

export type ReleasePlan = { kind: 'nothing' } | { kind: 'release'; tag: string };

export interface PlanReleaseParams {
    /** Commit subjects since the last release tag. */
    subjects: string[];
    /** The `v*` tags that exist. The next version is above the highest of them. */
    tags: string[];
}

type Bump = 'patch' | 'minor' | 'major';

/** Which heading of the release notes a change goes under. */
export type ChangeGroupKind = 'breaking' | 'features' | 'fixes' | 'performance';

export interface Version {
    major: number;
    minor: number;
    patch: number;
}

interface Change {
    type: string;
    breaking: boolean;
    description: string;
    /** The number in the ` (#N)` a squash merge appends. */
    pullRequest: number | undefined;
}

/** The highest release tag (exact `vX.Y.Z`, compared numerically), or undefined before the first release. */
export function findLastReleaseTag(tags: string[]): string | undefined {
    let last: { tag: string; version: Version } | undefined;
    for (const tag of tags) {
        const version = parseReleaseTag(tag);
        if (version && (!last || compareVersions(version, last.version) > 0)) {
            last = { tag, version };
        }
    }
    return last?.tag;
}

/** The tag of the next release, from the subjects since the last release tag, or nothing when none is due. */
export function planRelease({ subjects, tags }: PlanReleaseParams): ReleasePlan {
    const bump = highestBump(subjects.map(parseChange));
    if (!bump) {
        return { kind: 'nothing' };
    }

    const lastTag = findLastReleaseTag(tags);
    const last = lastTag ? parseReleaseTag(lastTag) : undefined;
    const version = last ? applyBump(last, bump) : { major: 0, minor: 1, patch: 0 };
    return { kind: 'release', tag: formatTag(version) };
}

/** Markdown release notes: the user-visible changes grouped, one bullet per commit subject. */
export function renderNotes(subjects: string[]): string {
    const changes = subjects.map(parseChange).filter(isUserVisible);
    const groups: { kind: ChangeGroupKind; entries: Change[] }[] = [
        { kind: 'breaking', entries: changes.filter(change => change.breaking) },
        { kind: 'features', entries: changes.filter(change => !change.breaking && change.type === 'feat') },
        { kind: 'fixes', entries: changes.filter(change => !change.breaking && change.type === 'fix') },
        { kind: 'performance', entries: changes.filter(change => !change.breaking && change.type === 'perf') },
    ];

    const sections = groups
        .filter(({ entries }) => entries.length > 0)
        .map(({ kind, entries }) => {
            const lines = entries.map(
                ({ description, pullRequest }) =>
                    `- ${capitalise(description)}${pullRequest === undefined ? '' : ` (#${pullRequest})`}`,
            );
            return `## ${GROUP_TITLES[kind]}\n\n${lines.join('\n')}`;
        });
    return sections.length > 0 ? `${sections.join('\n\n')}\n` : '';
}

/** A subject with no valid form (a merge commit, a `BREAKING CHANGE:` footer line) is no change at all. */
function parseChange(subject: string): Change | undefined {
    const suffix = PULL_REQUEST_SUFFIX.exec(subject);
    const match = SUBJECT.exec(suffix ? subject.slice(0, suffix.index) : subject);
    if (!match) {
        return undefined;
    }
    const [, type, bang, description] = match;
    if (type === undefined || description === undefined) {
        return undefined;
    }
    return {
        type,
        breaking: bang !== undefined,
        description,
        pullRequest: suffix?.[1] === undefined ? undefined : Number(suffix[1]),
    };
}

function isUserVisible(change: Change | undefined): change is Change {
    if (!change) {
        return false;
    }
    return change.breaking || change.type === 'feat' || change.type === 'fix' || change.type === 'perf';
}

function highestBump(changes: (Change | undefined)[]): Bump | undefined {
    let bump: Bump | undefined;
    for (const change of changes) {
        if (!isUserVisible(change)) {
            continue;
        }
        if (change.breaking) {
            return 'major';
        }
        bump = change.type === 'feat' ? 'minor' : (bump ?? 'patch');
    }
    return bump;
}

// A breaking change is a minor bump while the app is 0.x, because 1.0 is a decision and not an accident.
function applyBump(version: Version, bump: Bump): Version {
    const { major, minor, patch } = version;
    if (bump === 'major' && major > 0) {
        return { major: major + 1, minor: 0, patch: 0 };
    }
    if (bump === 'major' || bump === 'minor') {
        return { major, minor: minor + 1, patch: 0 };
    }
    return { major, minor, patch: patch + 1 };
}

function parseReleaseTag(tag: string): Version | undefined {
    const match = RELEASE_TAG.exec(tag);
    if (!match) {
        return undefined;
    }
    const [, major, minor, patch] = match.map(Number);
    if (major === undefined || minor === undefined || patch === undefined) {
        return undefined;
    }
    return { major, minor, patch };
}

function compareVersions(a: Version, b: Version): number {
    return a.major - b.major || a.minor - b.minor || a.patch - b.patch;
}

function formatTag({ major, minor, patch }: Version): string {
    return `v${major}.${minor}.${patch}`;
}

function capitalise(text: string): string {
    return text.charAt(0).toUpperCase() + text.slice(1);
}
