// Jest stub for lightning/modal (not shipped with sfdx-lwc-jest).
import { LightningElement } from 'lwc';

export default class LightningModal extends LightningElement {
    static open = jest.fn();
    close = jest.fn();
}
