/**
 * Shared helpers for the IT Asset Tracker components.
 */

export const CONDITION_OPTIONS = ['New', 'Good', 'Fair', 'Poor', 'Damaged'].map((value) => ({
    label: value,
    value
}));

export const DISPOSAL_OPTIONS = ['Recycled', 'Donated', 'Sold', 'Destroyed', 'Returned to Vendor'].map((value) => ({
    label: value,
    value
}));

/**
 * What each lifecycle action looks like and which inputs its dialog asks for.
 * The order here is the order of the buttons.
 */
export const ACTIONS = {
    RECEIVE: { label: 'Receive', variant: 'brand', fields: ['note'], noteLabel: 'Note (optional)' },
    ASSIGN: { label: 'Assign', variant: 'brand', fields: ['employee', 'expectedReturnDate', 'note'], noteLabel: 'Note (optional)' },
    RETURN_ASSET: { label: 'Return', variant: 'brand', fields: ['condition', 'note'], noteLabel: 'Return notes' },
    REPAIR: { label: 'Send to Repair', variant: 'neutral', fields: ['vendor', 'note'], noteLabel: 'What is wrong?', noteRequired: true },
    COMPLETE_REPAIR: { label: 'Complete Repair', variant: 'brand', fields: ['cost', 'condition', 'note'], noteLabel: 'What was fixed?' },
    REPORT_LOST: { label: 'Report Lost', variant: 'destructive-text', fields: ['note'], noteLabel: 'What happened?' },
    MARK_FOUND: { label: 'Mark Found', variant: 'brand', fields: ['condition', 'note'], noteLabel: 'Where was it found?', noteRequired: true },
    RETIRE: { label: 'Retire', variant: 'destructive-text', fields: ['note'], noteLabel: 'Reason (optional)' },
    DISPOSE: { label: 'Dispose', variant: 'destructive', fields: ['disposalMethod', 'note'], noteLabel: 'Note (optional)' }
};

export function actionConfig(name) {
    return ACTIONS[name] || { label: name, variant: 'neutral', fields: ['note'], noteLabel: 'Note' };
}

/** Sorts action names into the button order defined in ACTIONS. */
export function orderActions(names) {
    const order = Object.keys(ACTIONS);
    return [...(names || [])].sort((a, b) => order.indexOf(a) - order.indexOf(b));
}

/**
 * Plain-language answer to "is this asset new?" for the timeline header.
 * @returns {{ isNew: boolean, label: string, detail: string }}
 */
export function describeUsage(previousAssignments, repairs) {
    const before = previousAssignments || 0;
    const fixes = repairs || 0;
    if (before === 0 && fixes === 0) {
        return { isNew: true, label: 'New', detail: 'No one has used this asset before, and it has never been repaired.' };
    }
    const parts = [];
    if (before > 0) {
        parts.push(`used by ${before} ${before === 1 ? 'person' : 'people'} before`);
    }
    if (fixes > 0) {
        parts.push(`repaired ${fixes} ${fixes === 1 ? 'time' : 'times'}`);
    }
    const detail = parts.join(' and ');
    return { isNew: false, label: 'Used', detail: detail.charAt(0).toUpperCase() + detail.slice(1) + '.' };
}

/** Turns an Apex/LDS error into a readable message. */
export function reduceError(error) {
    if (!error) {
        return 'Unknown error';
    }
    if (Array.isArray(error.body)) {
        return error.body.map((e) => e.message).join(', ');
    }
    if (error.body && typeof error.body.message === 'string') {
        return error.body.message;
    }
    if (typeof error.message === 'string') {
        return error.message;
    }
    return 'Unknown error';
}
