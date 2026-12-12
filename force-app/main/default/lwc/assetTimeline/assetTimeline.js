import { LightningElement, api, wire } from 'lwc';
import { getRecord } from 'lightning/uiRecordApi';
import { refreshApex } from '@salesforce/apex';
import getTimeline from '@salesforce/apex/AssetTimelineController.getTimeline';
import STATUS_FIELD from '@salesforce/schema/IT_Asset__c.Status__c';
import { describeUsage, reduceError } from 'c/lifecycleUtils';

const ICONS = {
    Created: 'utility:add',
    Receive: 'utility:download',
    Assign: 'utility:user',
    Return: 'utility:undo',
    Repair: 'utility:settings',
    'Complete Repair': 'utility:check',
    'Issue Reported': 'utility:warning',
    'Report Lost': 'utility:question',
    'Mark Found': 'utility:search',
    Retire: 'utility:archive',
    Dispose: 'utility:delete'
};

/**
 * Asset record page: answers "is this asset new?" and lists every lifecycle
 * event, newest first. Works for employees on the assets they hold.
 */
export default class AssetTimeline extends LightningElement {
    @api recordId;

    timeline;
    error;
    wiredTimeline;
    lastStatus;

    @wire(getTimeline, { assetId: '$recordId' })
    handleTimeline(result) {
        this.wiredTimeline = result;
        if (result.data) {
            this.timeline = result.data;
            this.error = undefined;
        } else if (result.error) {
            this.error = reduceError(result.error);
            this.timeline = undefined;
        }
    }

    // Refresh the timeline whenever the asset's status changes on the page.
    @wire(getRecord, { recordId: '$recordId', fields: [STATUS_FIELD] })
    handleRecord({ data }) {
        if (!data) {
            return;
        }
        const status = data.fields.Status__c.value;
        if (this.lastStatus !== undefined && status !== this.lastStatus && this.wiredTimeline) {
            refreshApex(this.wiredTimeline);
        }
        this.lastStatus = status;
    }

    get usage() {
        return this.timeline ? describeUsage(this.timeline.previousAssignments, this.timeline.repairs) : undefined;
    }

    get usageBadgeClass() {
        return this.usage && this.usage.isNew ? 'slds-theme_success' : 'slds-theme_warning';
    }

    get asset() {
        return this.timeline ? this.timeline.asset : {};
    }

    get events() {
        if (!this.timeline) {
            return [];
        }
        return this.timeline.events.map((event) => {
            const move =
                event.From_Status__c && event.To_Status__c
                    ? `${event.From_Status__c} → ${event.To_Status__c}`
                    : event.To_Status__c || '';
            return {
                id: event.Id,
                action: event.Action__c,
                icon: ICONS[event.Action__c] || 'utility:record',
                move,
                when: event.Changed_At__c,
                note: event.Note__c,
                who: event.Employee__r ? event.Employee__r.Name : null,
                by: event.Changed_By__r ? event.Changed_By__r.Name : null
            };
        });
    }

    get hasEvents() {
        return this.events.length > 0;
    }
}
