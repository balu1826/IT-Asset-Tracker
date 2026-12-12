/**
 * Lets Flows run asset lifecycle actions (used by the Return Asset screen flow).
 * Bulk-safe: all requests from one flow batch go to the service in a single call.
 */
public with sharing class AssetLifecycleInvocable {
    public class Request {
        @InvocableVariable(required=true label='Asset Id')
        public Id assetId;
        @InvocableVariable(
            required=true
            label='Action'
            description='RECEIVE, ASSIGN, RETURN_ASSET, REPAIR, COMPLETE_REPAIR, REPORT_LOST, MARK_FOUND, RETIRE or DISPOSE'
        )
        public String action;
        @InvocableVariable(label='Employee Id')
        public Id employeeId;
        @InvocableVariable(label='Expected Return Date')
        public Date expectedReturnDate;
        @InvocableVariable(label='Condition')
        public String condition;
        @InvocableVariable(label='Note')
        public String note;
        @InvocableVariable(label='Cost')
        public Decimal cost;
        @InvocableVariable(label='Disposal Method')
        public String disposalMethod;
    }

    public class Result {
        @InvocableVariable(label='Success')
        public Boolean success;
        @InvocableVariable(label='Message')
        public String message;
    }

    @InvocableMethod(
        label='Run Asset Lifecycle Action'
        description='Moves an asset through its lifecycle using the same rules as the asset page.'
        category='IT Asset Tracker'
    )
    public static List<Result> run(List<Request> requests) {
        List<AssetLifecycleService.LifecycleRequest> lifecycleRequests = new List<AssetLifecycleService.LifecycleRequest>();
        String error;
        try {
            for (Request request : requests) {
                AssetLifecycleService.LifecycleRequest lifecycleRequest = new AssetLifecycleService.LifecycleRequest(
                    request.assetId,
                    toAction(request.action)
                );
                lifecycleRequest.employeeId = request.employeeId;
                lifecycleRequest.expectedReturnDate = request.expectedReturnDate;
                lifecycleRequest.condition = request.condition;
                lifecycleRequest.note = request.note;
                lifecycleRequest.cost = request.cost;
                lifecycleRequest.disposalMethod = request.disposalMethod;
                lifecycleRequests.add(lifecycleRequest);
            }
            AssetLifecycleService.execute(lifecycleRequests);
        } catch (AssetLifecycleException e) {
            error = e.getMessage();
        }

        List<Result> results = new List<Result>();
        for (Request request : requests) {
            Result result = new Result();
            result.success = error == null;
            result.message = error == null ? 'Done.' : error;
            results.add(result);
        }
        return results;
    }

    private static AssetLifecycleService.Action toAction(String name) {
        for (AssetLifecycleService.Action candidate : AssetLifecycleService.Action.values()) {
            if (candidate.name() == name) {
                return candidate;
            }
        }
        throw new AssetLifecycleException('Unknown action: ' + name);
    }
}
