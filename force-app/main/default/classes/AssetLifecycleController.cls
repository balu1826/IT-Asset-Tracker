/**
 * Backs the assetLifecycleActions component: which actions the user can take on
 * an asset right now, and running one of them.
 */
public with sharing class AssetLifecycleController {
    public class AssetActions {
        @AuraEnabled
        public String assetName;
        @AuraEnabled
        public String status;
        @AuraEnabled
        public List<String> actions;
    }

    @AuraEnabled
    public static AssetActions getAssetActions(Id assetId) {
        List<IT_Asset__c> assets = [SELECT Id, Name, Status__c FROM IT_Asset__c WHERE Id = :assetId WITH USER_MODE];
        if (assets.isEmpty()) {
            throw auraError('Asset not found, or you do not have access to it.');
        }
        AssetActions result = new AssetActions();
        result.assetName = assets[0].Name;
        result.status = assets[0].Status__c;
        result.actions = AssetLifecycleService.availableActions(assets[0].Status__c);
        return result;
    }

    /**
     * @param details optional values from the action dialog: employeeId, expectedReturnDate
     *                (yyyy-mm-dd), requestId, condition, note, vendorId, cost, disposalMethod
     */
    @AuraEnabled
    public static void runAction(Id assetId, String action, Map<String, Object> details) {
        AssetLifecycleService.LifecycleRequest request = new AssetLifecycleService.LifecycleRequest(
            assetId,
            toAction(action)
        );
        Map<String, Object> values = details == null ? new Map<String, Object>() : details;
        request.employeeId = toId(values.get('employeeId'));
        request.requestId = toId(values.get('requestId'));
        request.vendorId = toId(values.get('vendorId'));
        request.expectedReturnDate = toDate(values.get('expectedReturnDate'));
        request.condition = toText(values.get('condition'));
        request.note = toText(values.get('note'));
        request.disposalMethod = toText(values.get('disposalMethod'));
        request.cost = toDecimal(values.get('cost'));
        try {
            AssetLifecycleService.execute(request);
        } catch (AssetLifecycleException e) {
            throw auraError(e.getMessage());
        }
    }

    @TestVisible
    private static AssetLifecycleService.Action toAction(String name) {
        for (AssetLifecycleService.Action candidate : AssetLifecycleService.Action.values()) {
            if (candidate.name() == name) {
                return candidate;
            }
        }
        throw auraError('Unknown action: ' + name);
    }

    private static String toText(Object value) {
        String text = value == null ? null : String.valueOf(value).trim();
        return String.isBlank(text) ? null : text;
    }

    private static Id toId(Object value) {
        String text = toText(value);
        return text == null ? null : Id.valueOf(text);
    }

    private static Date toDate(Object value) {
        String text = toText(value);
        return text == null ? null : Date.valueOf(text);
    }

    private static Decimal toDecimal(Object value) {
        String text = toText(value);
        return text == null ? null : Decimal.valueOf(text);
    }

    private static AuraHandledException auraError(String message) {
        AuraHandledException e = new AuraHandledException(message);
        e.setMessage(message);
        return e;
    }
}
