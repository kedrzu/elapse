/** The part of a GitHub release (`GET /repos/…/releases/latest`) the download link is read from. */
export interface GithubRelease {
    tag_name: string;
    draft: boolean;
    prerelease: boolean;
    assets: { name: string; browser_download_url: string }[];
}

/** What the Download buttons lead to. `version` is missing when only the releases page is known. */
export interface Download {
    url: string;
    version?: string;
}

/**
 * The `Elapse-<version>.zip` of a release, with the version its tag names. Throws when the release has none: a page
 * without a working Download must not be published.
 */
export function pickDownload(release: GithubRelease): Required<Download> {
    if (release.draft || release.prerelease) {
        throw new Error(`${release.tag_name} is a draft or a pre-release, not a version to offer for download`);
    }

    const version = release.tag_name.replace(/^v/, '');
    const name = `Elapse-${version}.zip`;
    const asset = release.assets.find(candidate => candidate.name === name);
    if (!asset) {
        const names = release.assets.map(candidate => candidate.name).join(', ') || 'no files';
        throw new Error(`Release ${release.tag_name} has no ${name} (it has ${names})`);
    }

    return { url: asset.browser_download_url, version };
}
