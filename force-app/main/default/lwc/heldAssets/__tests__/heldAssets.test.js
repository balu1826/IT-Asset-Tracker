import { createElement } from 'lwc';
import HeldAssets from 'c/heldAssets';
import getHeldAssets from '@salesforce/apex/HeldAssetsController.getHeldAssets';

jest.mock(
    '@salesforce/apex/HeldAssetsController.getHeldAssets',
    () => {
        const { createApexTestWireAdapter } = require('@salesforce/sfdx-lwc-jest');
        return { default: createApexTestWireAdapter(jest.fn()) };
    },
    { virtual: true }
);
jest.mock('@salesforce/apex/HeldAssetsController.reportIssue', () => ({ default: jest.fn() }), { virtual: true });

const flushPromises = () => new Promise((resolve) => setTimeout(resolve, 0));

describe('c-held-assets', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
    });

    it('lists my assets with a report button and flags overdue ones', async () => {
        const element = createElement('c-held-assets', { is: HeldAssets });
        document.body.appendChild(element);

        getHeldAssets.emit([
            {
                assetId: 'a1',
                assetTag: 'AST-00001',
                category: 'Laptop',
                model: 'Dell Latitude',
                condition: 'Good',
                warrantyStatus: 'Active',
                expectedReturnDate: '2026-01-01',
                overdue: true
            }
        ]);
        await flushPromises();

        expect(element.shadowRoot.querySelector('lightning-card').title).toBe('My assets');
        expect(element.shadowRoot.querySelectorAll('.held-asset').length).toBe(1);
        const labels = [...element.shadowRoot.querySelectorAll('lightning-button')].map((b) => b.label);
        expect(labels).toEqual(['History', 'Report a problem']);
        expect(element.shadowRoot.textContent).toContain('(overdue)');
    });

    it('on an employee page, shows what they hold without the report button', async () => {
        const element = createElement('c-held-assets', { is: HeldAssets });
        element.recordId = 'e1';
        document.body.appendChild(element);

        getHeldAssets.emit([]);
        await flushPromises();

        expect(element.shadowRoot.querySelector('lightning-card').title).toBe('Assets held');
        expect(element.shadowRoot.textContent).toContain('does not hold any assets');
    });
});
