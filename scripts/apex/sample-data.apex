// Loads demo data: 3 vendors, 10 employees, 25 assets spread across every
// lifecycle status, and 3 asset requests. All status changes go through
// AssetLifecycleService, so each asset gets a real history timeline.
//
// Run as a user with the ITAT_System_Admin permission set:
//   sf apex run --file scripts/apex/sample-data.apex --target-org <alias>
// Safe to run twice: it stops if the sample assets already exist.

if ([SELECT COUNT() FROM IT_Asset__c WHERE Serial_Number__c LIKE 'SAMPLE-%'] > 0) {
    System.debug(LoggingLevel.WARN, 'Sample data already loaded. Nothing to do.');
    return;
}

// ---- vendors ----
List<Vendor__c> vendors = new List<Vendor__c>{
    new Vendor__c(Name = 'Northwind Computers', Contact_Name__c = 'Priya Nair', Email__c = 'sales@northwind.example.com',
        Support_Contract_End__c = Date.today().addMonths(18)),
    new Vendor__c(Name = 'Contoso Displays', Contact_Name__c = 'Ravi Kumar', Email__c = 'support@contoso.example.com',
        Support_Contract_End__c = Date.today().addMonths(6)),
    new Vendor__c(Name = 'FixIt Repair Shop', Contact_Name__c = 'Meena Iyer', Email__c = 'jobs@fixit.example.com')
};
insert vendors;
Vendor__c northwind = vendors[0];
Vendor__c contoso = vendors[1];
Vendor__c repairShop = vendors[2];

// ---- employees ----
List<String> names = new List<String>{
    'Anita Rao', 'Kiran Reddy', 'Suresh Babu', 'Lakshmi Devi', 'Arjun Menon',
    'Divya Shah', 'Rahul Verma', 'Sneha Pillai', 'Vikram Singh', 'Fatima Khan'
};
List<String> departments = new List<String>{ 'Engineering', 'Finance', 'HR', 'IT', 'Marketing', 'Operations', 'Sales' };
List<Employee__c> employees = new List<Employee__c>();
for (Integer i = 0; i < names.size(); i++) {
    employees.add(new Employee__c(
        Name = names[i],
        Employee_Id__c = 'SAMPLE-E' + String.valueOf(101 + i),
        Email__c = names[i].toLowerCase().replace(' ', '.') + '@example.com',
        Department__c = departments[Math.mod(i, departments.size())],
        Location__c = Math.mod(i, 2) == 0 ? 'Hyderabad' : 'Bengaluru',
        Active__c = i != 9 // the last one has left the company
    ));
}
insert employees;

// ---- assets ----
// category, manufacturer, model, months since purchase, cost
List<List<Object>> specs = new List<List<Object>>{
    new List<Object>{ 'Laptop', 'Dell', 'Latitude 7450', 2, 1450 },
    new List<Object>{ 'Laptop', 'Dell', 'Latitude 7450', 2, 1450 },
    new List<Object>{ 'Laptop', 'Lenovo', 'ThinkPad T14', 14, 1300 },
    new List<Object>{ 'Laptop', 'Lenovo', 'ThinkPad T14', 14, 1300 },
    new List<Object>{ 'Laptop', 'Apple', 'MacBook Pro 14', 8, 2400 },
    new List<Object>{ 'Laptop', 'Apple', 'MacBook Air 13', 30, 1200 },
    new List<Object>{ 'Laptop', 'HP', 'EliteBook 840', 40, 1100 },
    new List<Object>{ 'Laptop', 'HP', 'EliteBook 840', 46, 1100 },
    new List<Object>{ 'Desktop', 'Dell', 'OptiPlex 7010', 20, 900 },
    new List<Object>{ 'Desktop', 'HP', 'Elite Mini 800', 52, 850 },
    new List<Object>{ 'Monitor', 'Dell', 'U2724D', 3, 450 },
    new List<Object>{ 'Monitor', 'Dell', 'U2724D', 3, 450 },
    new List<Object>{ 'Monitor', 'LG', '27UP850', 26, 400 },
    new List<Object>{ 'Monitor', 'LG', '27UP850', 26, 400 },
    new List<Object>{ 'Mobile Phone', 'Apple', 'iPhone 15', 10, 900 },
    new List<Object>{ 'Mobile Phone', 'Samsung', 'Galaxy S24', 6, 850 },
    new List<Object>{ 'Mobile Phone', 'Samsung', 'Galaxy S21', 38, 700 },
    new List<Object>{ 'Tablet', 'Apple', 'iPad Air', 12, 650 },
    new List<Object>{ 'Tablet', 'Samsung', 'Galaxy Tab S9', 1, 700 },
    new List<Object>{ 'Peripheral', 'Logitech', 'MX Keys Combo', 5, 150 },
    new List<Object>{ 'Peripheral', 'Jabra', 'Evolve2 65', 9, 220 },
    new List<Object>{ 'Network Device', 'Cisco', 'Meraki MR46', 24, 1100 },
    new List<Object>{ 'Network Device', 'Ubiquiti', 'UniFi U6 Pro', 0, 180 },
    new List<Object>{ 'Software License', 'Adobe', 'Creative Cloud (1 year)', 4, 600 },
    new List<Object>{ 'Laptop', 'Lenovo', 'ThinkPad X1 Carbon', 0, 1900 }
};
List<IT_Asset__c> assets = new List<IT_Asset__c>();
for (Integer i = 0; i < specs.size(); i++) {
    List<Object> spec = specs[i];
    String category = (String) spec[0];
    Integer monthsOld = (Integer) spec[3];
    Date purchased = Date.today().addMonths(-monthsOld);
    Integer life = category == 'Software License' ? 12 : (category == 'Peripheral' ? 24 : 36);
    // the last two are still on order
    Boolean onOrder = i >= specs.size() - 2;
    assets.add(new IT_Asset__c(
        Serial_Number__c = 'SAMPLE-' + String.valueOf(1001 + i),
        Category__c = category,
        Manufacturer__c = (String) spec[1],
        Model__c = (String) spec[2],
        Purchase_Date__c = purchased,
        Purchase_Cost__c = (Integer) spec[4],
        Useful_Life_Months__c = life,
        // warranties: some ending within 90 days so the report has rows
        Warranty_End_Date__c = Math.mod(i, 5) == 0 ? Date.today().addDays(20 + i) : purchased.addMonths(life),
        Vendor__c = category == 'Monitor' ? contoso.Id : northwind.Id,
        Location__c = Math.mod(i, 2) == 0 ? 'Hyderabad' : 'Bengaluru',
        Condition__c = monthsOld > 24 ? 'Good' : 'New',
        Status__c = onOrder ? 'In Procurement' : 'Available'
    ));
}
insert assets;

// Each step below is one lifecycle call covering several assets.
AssetLifecycleService.LifecycleRequest req;
List<AssetLifecycleService.LifecycleRequest> step;

// ---- step 1: assign 14 assets (one of the laptops will later be returned) ----
step = new List<AssetLifecycleService.LifecycleRequest>();
Map<Integer, Integer> assignTo = new Map<Integer, Integer>{
    0 => 0, 2 => 1, 3 => 2, 4 => 3, 5 => 4, 7 => 5, 8 => 6,
    10 => 0, 12 => 1, 14 => 3, 15 => 7, 16 => 8, 17 => 6, 20 => 2
};
for (Integer a : assignTo.keySet()) {
    req = new AssetLifecycleService.LifecycleRequest(assets[a].Id, AssetLifecycleService.Action.ASSIGN);
    req.employeeId = employees[assignTo.get(a)].Id;
    req.expectedReturnDate = a == 20 ? Date.today().addDays(7) : null;
    req.note = 'Issued from sample data';
    step.add(req);
}
AssetLifecycleService.execute(step);

// ---- step 2: returns, repairs, losses, retirements ----
step = new List<AssetLifecycleService.LifecycleRequest>();
// Kiran returns the ThinkPad, so it has a previous owner
req = new AssetLifecycleService.LifecycleRequest(assets[2].Id, AssetLifecycleService.Action.RETURN_ASSET);
req.condition = 'Good';
req.note = 'Moved to a new team';
step.add(req);
// Kiran also hands back the LG monitor, so there is a used asset in stock
req = new AssetLifecycleService.LifecycleRequest(assets[12].Id, AssetLifecycleService.Action.RETURN_ASSET);
req.condition = 'Good';
req.note = 'Desk move';
step.add(req);
// Arjun's MacBook Air goes for repair
req = new AssetLifecycleService.LifecycleRequest(assets[5].Id, AssetLifecycleService.Action.REPAIR);
req.vendorId = repairShop.Id;
req.note = 'Keyboard keys not working';
step.add(req);
// a spare monitor goes for repair
req = new AssetLifecycleService.LifecycleRequest(assets[13].Id, AssetLifecycleService.Action.REPAIR);
req.vendorId = contoso.Id;
req.note = 'Dead pixels';
step.add(req);
// Vikram loses the old Galaxy
req = new AssetLifecycleService.LifecycleRequest(assets[16].Id, AssetLifecycleService.Action.REPORT_LOST);
req.note = 'Lost while travelling';
step.add(req);
// old desktop and old laptop are retired from stock
req = new AssetLifecycleService.LifecycleRequest(assets[9].Id, AssetLifecycleService.Action.RETIRE);
req.note = 'End of life';
step.add(req);
req = new AssetLifecycleService.LifecycleRequest(assets[6].Id, AssetLifecycleService.Action.RETIRE);
req.note = 'End of life';
step.add(req);
// the new laptop arrives
req = new AssetLifecycleService.LifecycleRequest(assets[24].Id, AssetLifecycleService.Action.RECEIVE);
step.add(req);
AssetLifecycleService.execute(step);

// ---- step 3: finish one repair, reassign the returned ThinkPad, dispose one retired asset ----
step = new List<AssetLifecycleService.LifecycleRequest>();
req = new AssetLifecycleService.LifecycleRequest(assets[13].Id, AssetLifecycleService.Action.COMPLETE_REPAIR);
req.cost = 120;
req.condition = 'Good';
req.note = 'Panel replaced';
step.add(req);
req = new AssetLifecycleService.LifecycleRequest(assets[2].Id, AssetLifecycleService.Action.ASSIGN);
req.employeeId = employees[8].Id;
req.note = 'Second owner';
step.add(req);
req = new AssetLifecycleService.LifecycleRequest(assets[9].Id, AssetLifecycleService.Action.DISPOSE);
req.disposalMethod = 'Recycled';
req.note = 'Sent to e-waste recycler';
step.add(req);
AssetLifecycleService.execute(step);

// ---- one overdue loan: push the headset's expected return into the past ----
// (moves the assigned date back too, so Expected_Return_After_Assign still passes)
Asset_Assignment__c loan = [
    SELECT Id FROM Asset_Assignment__c
    WHERE Asset__c = :assets[20].Id AND Returned_Date__c = NULL
    LIMIT 1
];
loan.Assigned_Date__c = Date.today().addDays(-30);
loan.Expected_Return_Date__c = Date.today().addDays(-5);
update loan;

// ---- asset requests ----
insert new List<Asset_Request__c>{
    new Asset_Request__c(Employee__c = employees[4].Id, Category_Needed__c = 'Laptop',
        Justification__c = 'My laptop is in repair and I have a client demo.', Needed_By__c = Date.today().addDays(3)),
    new Asset_Request__c(Employee__c = employees[5].Id, Category_Needed__c = 'Monitor',
        Justification__c = 'Second screen for design work.', Needed_By__c = Date.today().addDays(14)),
    new Asset_Request__c(Employee__c = employees[7].Id, Category_Needed__c = 'Peripheral',
        Justification__c = 'Headset for support calls.', Needed_By__c = Date.today().addDays(7))
};

System.debug(LoggingLevel.INFO, 'Sample data loaded: ' + vendors.size() + ' vendors, ' + employees.size()
    + ' employees, ' + assets.size() + ' assets, 3 requests.');
