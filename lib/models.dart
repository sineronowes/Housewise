import 'package:flutter/material.dart';

const List<String> expenseCats = [
  'food',
  'rent',
  'school',
  'fuel',
  'utilities',
  'health',
  'transport',
  'shopping',
  'other',
];

const List<String> incomeCats = [
  'salary',
  'business',
  'rental',
  'other_income',
];

const List<String> utilityTypes = [
  'electricity',
  'gas',
  'water',
  'internet',
  'phone',
];

IconData catIcon(String c) {
  switch (c) {
    case 'food':
      return Icons.restaurant;
    case 'rent':
      return Icons.home;
    case 'school':
      return Icons.school;
    case 'fuel':
      return Icons.local_gas_station;
    case 'utilities':
      return Icons.receipt_long;
    case 'health':
      return Icons.medical_services;
    case 'transport':
      return Icons.directions_bus;
    case 'shopping':
      return Icons.shopping_bag;
    case 'salary':
      return Icons.payments;
    case 'business':
      return Icons.store;
    case 'rental':
      return Icons.apartment;
    case 'other_income':
      return Icons.add_circle_outline;
    default:
      return Icons.category;
  }
}

IconData utilIcon(String t) {
  switch (t) {
    case 'electricity':
      return Icons.bolt;
    case 'gas':
      return Icons.local_fire_department;
    case 'water':
      return Icons.water_drop;
    case 'internet':
      return Icons.wifi;
    case 'phone':
      return Icons.phone_android;
    default:
      return Icons.receipt;
  }
}
