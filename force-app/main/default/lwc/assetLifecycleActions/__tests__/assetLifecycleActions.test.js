import { createElement } from 'lwc';
import AssetLifecycleActions from 'c/assetLifecycleActions';
import getAssetActions from '@salesforce/apex/AssetLifecycleController.getAssetActions';

jest.mock(
    '@salesforce/apex/AssetLifecycleController.getAssetActions',
    () => ({ default: jest.fn() }),
    { virtual: true }
);
jest.mock(
    '@salesforce/apex/AssetLifecycleController.runAction',
    () => ({ default: jest.fn() }),
    { virtual: true }
);

const flushPromises = () => new Promise((resolve) => setTimeout(resolve, 0));

function mount() {
    const element = createElement('c-asset-lifecycle-actions', { is: AssetLifecycleActions });
    element.recordId = 'a00000000000001AAA';
    document.body.appendChild(element);
    return element;
}

describe('c-asset-lifecycle-actions', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
    });

    it('shows the allowed actions in lifecycle order', async () => {
        getAssetActions.mockResolvedValue({ status: 'Available', assetName: 'AST-00001', actions: ['RETIRE', 'ASSIGN'] });
        const element = mount();
        await flushPromises();

        const labels = [...element.shadowRoot.querySelectorAll('lightning-button')].map((b) => b.label);
        expect(labels).toEqual(['Assign', 'Retire']);
        expect(element.shadowRoot.querySelector('lightning-badge').label).toBe('Available');
        expect(getAssetActions).toHaveBeenCalledWith({ assetId: 'a00000000000001AAA' });
    });

    it('explains when there is nothing to do', async () => {
        getAssetActions.mockResolvedValue({ status: 'Disposed', assetName: 'AST-00002', actions: [] });
        const element = mount();
        await flushPromises();

        expect(element.shadowRoot.querySelectorAll('lightning-button').length).toBe(0);
        expect(element.shadowRoot.textContent).toContain('disposed of');
    });

    it('shows the server error', async () => {
        getAssetActions.mockRejectedValue({ body: { message: 'Asset not found' } });
        const element = mount();
        await flushPromises();

        expect(element.shadowRoot.querySelector('.slds-text-color_error').textContent).toBe('Asset not found');
    });
});
