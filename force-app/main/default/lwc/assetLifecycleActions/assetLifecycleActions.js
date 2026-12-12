import { LightningElement, api } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { notifyRecordUpdateAvailable } from 'lightning/uiRecordApi';
import getAssetActions from '@salesforce/apex/AssetLifecycleController.getAssetActions';
import runAction from '@salesforce/apex/AssetLifecycleController.runAction';
import LifecycleActionModal from 'c/lifecycleActionModal';
import { actionConfig, orderActions, reduceError } from 'c/lifecycleUtils';

/**
 * Asset record page: shows the current status and only the lifecycle buttons
 * the user is allowed to use from that status.
 */
export default class AssetLifecycleActions extends LightningElement {
    @api recordId;

    status;
    assetName;
    actions = [];
    error;
    isLoading = true;
    isWorking = false;

    connectedCallback() {
        this.load();
    }

    async load() {
        this.isLoading = true;
        try {
            const result = await getAssetActions({ assetId: this.recordId });
            this.status = result.status;
            this.assetName = result.assetName;
            this.actions = orderActions(result.actions).map((name) => ({ name, ...actionConfig(name) }));
            this.error = undefined;
        } catch (error) {
            this.error = reduceError(error);
            this.actions = [];
        } finally {
            this.isLoading = false;
        }
    }

    get hasActions() {
        return this.actions.length > 0;
    }

    get noActionsMessage() {
        return this.status === 'Disposed'
            ? 'This asset has been disposed of. Its history stays below.'
            : 'There are no actions you can take on this asset.';
    }

    async handleAction(event) {
        const action = event.target.dataset.action;
        const details = await LifecycleActionModal.open({
            size: 'small',
            label: actionConfig(action).label,
            action,
            assetName: this.assetName
        });
        if (!details) {
            return; // cancelled
        }
        this.isWorking = true;
        try {
            await runAction({ assetId: this.recordId, action, details });
            this.dispatchEvent(
                new ShowToastEvent({
                    title: `${actionConfig(action).label} done`,
                    message: `${this.assetName} has been updated.`,
                    variant: 'success'
                })
            );
            await notifyRecordUpdateAvailable([{ recordId: this.recordId }]);
        } catch (error) {
            this.dispatchEvent(
                new ShowToastEvent({ title: 'Could not complete the action', message: reduceError(error), variant: 'error' })
            );
        } finally {
            this.isWorking = false;
            await this.load();
        }
    }
}
