import { api } from 'lwc';
import LightningModal from 'lightning/modal';
import { actionConfig, CONDITION_OPTIONS, DISPOSAL_OPTIONS } from 'c/lifecycleUtils';

/**
 * Collects the inputs for one lifecycle action and closes with them.
 * Usage: const details = await LifecycleActionModal.open({ action: 'ASSIGN', assetName: 'AST-00001' });
 * Resolves to undefined when the user cancels.
 */
export default class LifecycleActionModal extends LightningModal {
    @api action;
    @api assetName;

    conditionOptions = CONDITION_OPTIONS;
    disposalOptions = DISPOSAL_OPTIONS;
    employeeFilter = {
        criteria: [{ fieldPath: 'Active__c', operator: 'eq', value: true }]
    };

    values = {};

    get config() {
        return actionConfig(this.action);
    }

    get heading() {
        return `${this.config.label}: ${this.assetName || ''}`;
    }

    get showEmployee() {
        return this.config.fields.includes('employee');
    }
    get showExpectedReturnDate() {
        return this.config.fields.includes('expectedReturnDate');
    }
    get showCondition() {
        return this.config.fields.includes('condition');
    }
    get showVendor() {
        return this.config.fields.includes('vendor');
    }
    get showCost() {
        return this.config.fields.includes('cost');
    }
    get showDisposalMethod() {
        return this.config.fields.includes('disposalMethod');
    }
    get showNote() {
        return this.config.fields.includes('note');
    }
    get noteLabel() {
        return this.config.noteLabel;
    }
    get noteRequired() {
        return Boolean(this.config.noteRequired);
    }
    get confirmVariant() {
        return this.config.variant === 'destructive' ? 'destructive' : 'brand';
    }

    handleRecordChange(event) {
        this.values = { ...this.values, [event.target.dataset.field]: event.detail.recordId };
    }

    handleChange(event) {
        this.values = { ...this.values, [event.target.dataset.field]: event.detail.value };
    }

    handleCancel() {
        this.close();
    }

    handleConfirm() {
        const inputs = [...this.template.querySelectorAll('[data-validate]')];
        const inputsValid = inputs.reduce((ok, input) => input.reportValidity() && ok, true);
        const picker = this.template.querySelector('lightning-record-picker[data-field="employeeId"]');
        let pickerValid = true;
        if (picker && !this.values.employeeId) {
            picker.setCustomValidity('Choose an employee.');
            pickerValid = false;
        } else if (picker) {
            picker.setCustomValidity('');
        }
        if (picker) {
            picker.reportValidity();
        }
        if (inputsValid && pickerValid) {
            this.close({ ...this.values });
        }
    }
}
