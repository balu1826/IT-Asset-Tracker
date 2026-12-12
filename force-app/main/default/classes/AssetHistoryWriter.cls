/**
 * Writes Asset_History__c audit rows.
 *
 * Runs without sharing on purpose: no user has create access to Asset_History__c,
 * so audit rows can only come from this class and can't be forged or edited.
 */
public without sharing class AssetHistoryWriter {
    private static final Integer NOTE_LENGTH = 255;

    public static Asset_History__c row(Id assetId, String fromStatus, String toStatus, String action, String note) {
        return new Asset_History__c(
            Asset__c = assetId,
            From_Status__c = fromStatus,
            To_Status__c = toStatus,
            Action__c = action,
            Note__c = note == null ? null : note.abbreviate(NOTE_LENGTH),
            Changed_By__c = UserInfo.getUserId(),
            Changed_At__c = System.now()
        );
    }

    public static void write(List<Asset_History__c> rows) {
        if (!rows.isEmpty()) {
            insert rows;
        }
    }
}
