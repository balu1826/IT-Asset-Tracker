import { describeUsage, orderActions, reduceError, actionConfig } from 'c/lifecycleUtils';

describe('describeUsage', () => {
    it('calls an unused, never repaired asset new', () => {
        const usage = describeUsage(0, 0);
        expect(usage.isNew).toBe(true);
        expect(usage.label).toBe('New');
    });

    it('describes previous holders and repairs', () => {
        expect(describeUsage(1, 0).detail).toBe('Used by 1 person before.');
        expect(describeUsage(3, 2).detail).toBe('Used by 3 people before and repaired 2 times.');
        expect(describeUsage(0, 1).detail).toBe('Repaired 1 time.');
        expect(describeUsage(2, 1).isNew).toBe(false);
    });

    it('treats missing counts as zero', () => {
        expect(describeUsage(undefined, null).isNew).toBe(true);
    });
});

describe('orderActions', () => {
    it('puts buttons in lifecycle order', () => {
        expect(orderActions(['RETIRE', 'REPAIR', 'ASSIGN'])).toEqual(['ASSIGN', 'REPAIR', 'RETIRE']);
    });

    it('handles no actions', () => {
        expect(orderActions(undefined)).toEqual([]);
    });
});

describe('actionConfig', () => {
    it('requires a note when marking an asset found', () => {
        expect(actionConfig('MARK_FOUND').noteRequired).toBe(true);
    });

    it('falls back for unknown actions', () => {
        expect(actionConfig('SOMETHING').label).toBe('SOMETHING');
    });
});

describe('reduceError', () => {
    it('reads Apex and UI API error shapes', () => {
        expect(reduceError({ body: { message: 'Apex says no' } })).toBe('Apex says no');
        expect(reduceError({ body: [{ message: 'a' }, { message: 'b' }] })).toBe('a, b');
        expect(reduceError(new Error('plain'))).toBe('plain');
        expect(reduceError(undefined)).toBe('Unknown error');
    });
});
