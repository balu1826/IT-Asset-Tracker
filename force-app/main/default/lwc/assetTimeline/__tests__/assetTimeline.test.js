import { createElement } from 'lwc';
import AssetTimeline from 'c/assetTimeline';
import getTimeline from '@salesforce/apex/AssetTimelineController.getTimeline';

jest.mock(
    '@salesforce/apex/AssetTimelineController.getTimeline',
    () => {
        const { createApexTestWireAdapter } = require('@salesforce/sfdx-lwc-jest');
        return { default: createApexTestWireAdapter(jest.fn()) };
    },
    { virtual: true }
);

const TIMELINE = {
    asset: { Id: 'a00000000000001AAA', Condition__c: 'Good', Purchase_Date__c: '2026-01-10', Warranty_Status__c: 'Active' },
    previousAssignments: 2,
    repairs: 1,
    events: [
        {
            Id: 'h1',
            Action__c: 'Assign',
            From_Status__c: 'Available',
            To_Status__c: 'Assigned',
            Changed_At__c: '2026-12-01T10:00:00.000Z',
            Changed_By__r: { Name: 'IT Admin' }
        },
        { Id: 'h0', Action__c: 'Created', To_Status__c: 'In Procurement', Changed_At__c: '2026-01-10T10:00:00.000Z' }
    ]
};

const flushPromises = () => new Promise((resolve) => setTimeout(resolve, 0));

describe('c-asset-timeline', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
    });

    it('says whether the asset is new and lists its history', async () => {
        const element = createElement('c-asset-timeline', { is: AssetTimeline });
        element.recordId = 'a00000000000001AAA';
        document.body.appendChild(element);

        getTimeline.emit(TIMELINE);
        await flushPromises();

        expect(element.shadowRoot.querySelector('.usage-badge').label).toBe('Used');
        expect(element.shadowRoot.querySelector('.usage-detail').textContent).toBe(
            'Used by 2 people before and repaired 1 time.'
        );
        const events = element.shadowRoot.querySelectorAll('.event');
        expect(events.length).toBe(2);
        expect(events[0].textContent).toContain('Available → Assigned');
        expect(events[0].textContent).toContain('by IT Admin');
    });

    it('shows a brand new asset as New', async () => {
        const element = createElement('c-asset-timeline', { is: AssetTimeline });
        element.recordId = 'a00000000000001AAA';
        document.body.appendChild(element);

        getTimeline.emit({ ...TIMELINE, previousAssignments: 0, repairs: 0 });
        await flushPromises();

        expect(element.shadowRoot.querySelector('.usage-badge').label).toBe('New');
    });

    it('shows an error', async () => {
        const element = createElement('c-asset-timeline', { is: AssetTimeline });
        document.body.appendChild(element);

        getTimeline.error({ message: 'No access' });
        await flushPromises();

        expect(element.shadowRoot.querySelector('.slds-text-color_error')).not.toBeNull();
    });
});
