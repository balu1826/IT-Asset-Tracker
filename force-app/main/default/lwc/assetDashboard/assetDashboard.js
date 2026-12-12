import { LightningElement, wire } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import hasManageAssets from '@salesforce/customPermission/ITAT_Manage_Assets';
import getSummary from '@salesforce/apex/AssetDashboardController.getSummary';
import { reduceError } from 'c/lifecycleUtils';

/**
 * App home page: asset counts by status and the things IT should act on today.
 * Shows nothing to users without the Manage Assets permission.
 */
export default class AssetDashboard extends NavigationMixin(LightningElement) {
    summary;
    error;

    get canSee() {
        return hasManageAssets;
    }

    @wire(getSummary)
    handleSummary({ data, error }) {
        if (data) {
            this.summary = data;
            this.error = undefined;
        } else if (error) {
            this.error = reduceError(error);
        }
    }

    get statusTiles() {
        return this.summary ? this.summary.byStatus.map((s) => ({ key: s.status, label: s.status, total: s.total })) : [];
    }

    get alertTiles() {
        if (!this.summary) {
            return [];
        }
        return [
            { key: 'warranty', label: 'Warranties ending in 30 days', total: this.summary.warrantyExpiringSoon, objectApiName: 'IT_Asset__c' },
            { key: 'overdue', label: 'Overdue returns', total: this.summary.overdueReturns, objectApiName: 'IT_Asset__c' },
            { key: 'requests', label: 'Open requests', total: this.summary.openRequests, objectApiName: 'Asset_Request__c' },
            { key: 'repairs', label: 'Open repairs', total: this.summary.openRepairs, objectApiName: 'Maintenance_Record__c' }
        ].map((tile) => ({ ...tile, className: tile.total > 0 ? 'tile tile_alert' : 'tile' }));
    }

    handleOpenList(event) {
        this[NavigationMixin.Navigate]({
            type: 'standard__objectPage',
            attributes: { objectApiName: event.currentTarget.dataset.object, actionName: 'list' },
            state: { filterName: 'All' }
        });
    }
}
