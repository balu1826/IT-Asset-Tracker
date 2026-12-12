/**
 * Base class for every trigger handler (one trigger per object, no logic in triggers).
 *
 * A trigger only calls `new XyzTriggerHandler().run()`. The handler overrides the
 * context methods it needs. Handlers can be switched off by name, which is used
 * for bulk data loads and in tests.
 */
public virtual class TriggerHandler {
    private static Set<String> bypassedHandlers = new Set<String>();

    private final String handlerName;

    @TestVisible
    private System.TriggerOperation context;
    @TestVisible
    private List<SObject> newRecords;
    @TestVisible
    private Map<Id, SObject> oldRecordsById;

    public TriggerHandler(String handlerName) {
        this.handlerName = handlerName;
        if (Trigger.isExecuting) {
            this.context = Trigger.operationType;
            this.newRecords = Trigger.new;
            this.oldRecordsById = Trigger.oldMap;
        }
    }

    public void run() {
        if (context == null || isBypassed(handlerName)) {
            return;
        }
        switch on context {
            when BEFORE_INSERT {
                beforeInsert(newRecords);
            }
            when BEFORE_UPDATE {
                beforeUpdate(newRecords, oldRecordsById);
            }
            when BEFORE_DELETE {
                beforeDelete(oldRecordsById);
            }
            when AFTER_INSERT {
                afterInsert(newRecords);
            }
            when AFTER_UPDATE {
                afterUpdate(newRecords, oldRecordsById);
            }
            when AFTER_DELETE {
                afterDelete(oldRecordsById);
            }
            when AFTER_UNDELETE {
                afterUndelete(newRecords);
            }
        }
    }

    public static void bypass(String name) {
        bypassedHandlers.add(name);
    }

    public static void clearBypass(String name) {
        bypassedHandlers.remove(name);
    }

    public static Boolean isBypassed(String name) {
        return bypassedHandlers.contains(name);
    }

    protected virtual void beforeInsert(List<SObject> newList) {
    }
    protected virtual void beforeUpdate(List<SObject> newList, Map<Id, SObject> oldMap) {
    }
    protected virtual void beforeDelete(Map<Id, SObject> oldMap) {
    }
    protected virtual void afterInsert(List<SObject> newList) {
    }
    protected virtual void afterUpdate(List<SObject> newList, Map<Id, SObject> oldMap) {
    }
    protected virtual void afterDelete(Map<Id, SObject> oldMap) {
    }
    protected virtual void afterUndelete(List<SObject> newList) {
    }
}
