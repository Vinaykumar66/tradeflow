class BusinessTypeOption {
  final String value; // saved in the database
  final String label; // shown to the user
  const BusinessTypeOption(this.value, this.label);
}

const kBusinessTypes = <BusinessTypeOption>[
  BusinessTypeOption('factory', 'Factory / Manufacturing'),
  BusinessTypeOption('retail', 'Retail / Shop'),
  BusinessTypeOption('restaurant', 'Hotel / Restaurant'),
  BusinessTypeOption('service', 'Service provider'),
  BusinessTypeOption('pharmacy', 'Pharmacy'),
  BusinessTypeOption('other', 'Other'),
];
