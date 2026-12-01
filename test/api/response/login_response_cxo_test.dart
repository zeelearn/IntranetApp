import 'package:Intranet/api/response/login_response.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _baseEmployeeJson({
  dynamic isCXO,
  String? financeDashboardUrl,
}) {
  return <String, dynamic>{
    'employee_Id': 123,
    'employee_Code': '14001234',
    'employee_FirstName': 'Test',
    'employee_LastName': 'User',
    'isActive': true,
    'isBusinessHead': false,
    'isCEO': false,
    if (isCXO != null) 'isCXO': isCXO,
    if (financeDashboardUrl != null)
      'financeDashboardUrl': financeDashboardUrl,
  };
}

void main() {
  test('parses isCXO=1 and financeDashboardUrl from employeeDetails', () {
    final model = LoginResponseModel.fromJson(<String, dynamic>{
      'responseMessage': 'Success',
      'statusCode': 200,
      'responseData': <String, dynamic>{
        'employeeDetails': [
          _baseEmployeeJson(
            isCXO: 1,
            financeDashboardUrl: 'http://10.112.0.96:3010/login',
          ),
        ],
        'employeeRoles': [],
        'businessApplications': [],
      },
    });

    expect(model.responseData.effectiveIsCXO, isTrue);
    expect(
      model.responseData.effectiveFinanceDashboardUrl,
      'http://10.112.0.96:3010/login',
    );
    expect(model.responseData.employeeDetails.first.isCXO, isTrue);
  });

  test('parses isCXO=true and financeDashboardUrl from responseData level', () {
    final model = LoginResponseModel.fromJson(<String, dynamic>{
      'responseMessage': 'Success',
      'statusCode': 200,
      'responseData': <String, dynamic>{
        'employeeDetails': [_baseEmployeeJson()],
        'employeeRoles': [],
        'businessApplications': [],
        'isCXO': true,
        'financeDashboardUrl': 'http://10.112.0.96:3010/login',
      },
    });

    expect(model.responseData.effectiveIsCXO, isTrue);
    expect(
      model.responseData.effectiveFinanceDashboardUrl,
      'http://10.112.0.96:3010/login',
    );
  });

  test('defaults isCXO to false when missing or 0', () {
    final model = LoginResponseModel.fromJson(<String, dynamic>{
      'responseMessage': 'Success',
      'statusCode': 200,
      'responseData': <String, dynamic>{
        'employeeDetails': [_baseEmployeeJson(isCXO: 0)],
        'employeeRoles': [],
        'businessApplications': [],
      },
    });

    expect(model.responseData.effectiveIsCXO, isFalse);
    expect(model.responseData.effectiveFinanceDashboardUrl, isEmpty);
  });
}
