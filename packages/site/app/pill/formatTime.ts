/**
 * The app's two ways of writing time (`TimeFormatter.swift`): a running clock is `52:13` or `1:22:05`, a settled
 * total is `1h 07m`.
 */
export function formatClock(seconds: number): string {
    const whole = Math.max(0, Math.floor(seconds));
    const hours = Math.floor(whole / 3600);
    const minutes = Math.floor((whole % 3600) / 60);
    const rest = twoDigits(whole % 60);

    return hours > 0 ? `${hours}:${twoDigits(minutes)}:${rest}` : `${minutes}:${rest}`;
}

export function formatTotal(seconds: number): string {
    const minutes = Math.max(0, Math.floor(seconds / 60));
    const hours = Math.floor(minutes / 60);

    return hours > 0 ? `${hours}h ${twoDigits(minutes % 60)}m` : `${minutes}m`;
}

function twoDigits(value: number): string {
    return String(value).padStart(2, '0');
}
