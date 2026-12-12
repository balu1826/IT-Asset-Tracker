/**
 * Asset_Request__c trigger logic.
 *  - An employee always raises a request for themselves, starting as Submitted.
 *  - IT can log a request for any employee; if they leave it blank it is for themselves.
 */
public with sharing class AssetRequestTriggerHandler extends TriggerHandler {
    public AssetRequestTriggerHandler() {
        super('AssetRequestTriggerHandler');
    }

    protected override void beforeInsert(List<SObject> newList) {
        Boolean isItStaff = FeatureManagement.checkPermission(AssetLifecycleService.PERM_MANAGE);
        Employee__c me = AssetSelector.currentEmployee();
        for (Asset_Request__c request : (List<Asset_Request__c>) newList) {
            if (isItStaff) {
                if (request.Employee__c == null && me != null) {
                    request.Employee__c = me.Id;
                }
                continue;
            }
            if (me == null) {
                request.addError('Your login is not linked to an employee record yet. Ask IT to link it.');
                continue;
            }
            request.Employee__c = me.Id;
            request.Status__c = 'Submitted';
            request.Fulfilled_Asset__c = null;
            request.Decision_Notes__c = null;
        }
    }
}
