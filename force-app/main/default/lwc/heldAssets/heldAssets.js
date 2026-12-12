import { LightningElement, api, wire } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { refreshApex } from '@salesforce/apex';
import getHeldAssets from '@salesforce/apex/HeldAssetsController.getHeldAssets';
import reportIssue from '@salesforce/apex/HeldAssetsController.reportIssue';
import ReportIssueModal from 'c/reportIssueModal';
import { reduceError } from 'c/lifecycleUtils';

/**
 * Lists the assets someone holds.
 *  - On the home page (no recordId): "My assets" for the logged-in employee, with Report a problem.
 *  - On an Employee record page: what that employee holds, for IT.
 */
export default class HeldAssets extends NavigationMixin(LightningElement) {
    @api recordId;

    assets;
    error;
    wiredAssets;

    @wire(getHeldAssets, { employeeId: '$employeeId' })
    handleAssets(result) {
        this.wiredAssets = result;
        if (result.data) {
            this.assets = result.data.map((asset) => ({
                ...asset,
                dueClass: asset.overdue ? 'slds-text-color_error' : ''
            }));
            this.error = undefined;
        } else if (result.error) {
            this.error = reduceError(result.error);
            this.assets = undefined;
        }
    }

    get employeeId() {
        return this.recordId || null;
    }

    get isMine() {
        return !this.recordId;
    }

    get title() {
        return this.isMine ? 'My assets' : 'Assets held';
    }

    get hasAssets() {
        return Array.isArray(this.assets) && this.assets.length > 0;
    }

    get emptyMessage() {
        return this.isMine ? 'You do not hold any assets right now.' : 'This employee does not hold any assets.';
    }

    handleOpen(event) {
        this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: { recordId: event.currentTarget.dataset.id, objectApiName: 'IT_Asset__c', actionName: 'view' }
        });
    }

    async handleReport(event) {
        const assetId = event.currentTarget.dataset.id;
        const assetTag = event.currentTarget.dataset.tag;
        const issue = await ReportIssueModal.open({ size: 'small', label: 'Report a problem', assetTag });
        if (!issue) {
            return;
        }
        try {
            await reportIssue({ assetId, issue });
            this.dispatchEvent(
                new ShowToastEvent({ title: 'Sent to IT', message: `IT will look at ${assetTag}.`, variant: 'success' })
            );
            await refreshApex(this.wiredAssets);
        } catch (error) {
            this.dispatchEvent(new ShowToastEvent({ title: 'Could not send', message: reduceError(error), variant: 'error' }));
        }
    }
}
