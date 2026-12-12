import { api } from 'lwc';
import LightningModal from 'lightning/modal';

/**
 * Asks an employee to describe a fault. Resolves to the text, or undefined on cancel.
 */
export default class ReportIssueModal extends LightningModal {
    @api assetTag;
    issue = '';

    get heading() {
        return `Report a problem: ${this.assetTag || ''}`;
    }

    handleChange(event) {
        this.issue = event.detail.value;
    }

    handleCancel() {
        this.close();
    }

    handleSend() {
        const input = this.template.querySelector('lightning-textarea');
        if (input.reportValidity()) {
            this.close(this.issue.trim());
        }
    }
}
