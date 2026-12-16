import 'package:flutter/widgets.dart';

/// Groups form fields for validation without a [Form].
///
/// A [Form] calls `setState` whenever any of its fields changes, and every
/// field depends on it, so each keystroke rebuilds every field in the form.
/// On low-end phones that costs a dropped frame per keystroke in larger forms.
/// Fields inside a [FieldScope] rebuild on their own; the scope finds them only
/// when [validate], [save] or [reset] is called.
///
/// Field-level `autovalidateMode` keeps working. What is lost is the implicit
/// re-validation of every edited field when *another* field changes; a field
/// whose validator reads another field should call [revalidateEdited] when
/// that other field changes (for example, password confirmation).
///
/// Use a [Form] instead when the form itself sets `autovalidateMode`, since
/// that behaviour depends on the whole-form rebuild.
class FieldScope extends StatefulWidget {
  const FieldScope({super.key, required this.child});

  final Widget child;

  @override
  State<FieldScope> createState() => FieldScopeState();
}

class FieldScopeState extends State<FieldScope> {
  /// Fields built below this scope, excluding those owned by a nested [Form].
  List<FormFieldState<Object?>> get _fields {
    final fields = <FormFieldState<Object?>>[];
    void visit(Element element) {
      if (element.widget is Form) return;
      if (element is StatefulElement && element.state is FormFieldState) {
        fields.add(element.state as FormFieldState<Object?>);
      }
      element.visitChildren(visit);
    }

    (context as Element).visitChildren(visit);
    return fields;
  }

  /// Validates every field, showing all errors, and returns whether all pass.
  bool validate() {
    var valid = true;
    for (final field in _fields) {
      valid = field.validate() && valid;
    }
    return valid;
  }

  void save() {
    for (final field in _fields) {
      field.save();
    }
  }

  void reset() {
    for (final field in _fields) {
      field.reset();
    }
  }

  /// Re-checks auto-validating fields the user has already edited, as a [Form]
  /// would after any change, rebuilding only fields whose error would change.
  void revalidateEdited() {
    for (final field in _fields) {
      final live = switch (field.widget.autovalidateMode) {
        AutovalidateMode.always => true,
        AutovalidateMode.onUserInteraction => field.hasInteractedByUser,
        _ => false,
      };
      if (!live) continue;
      // Called dynamically: a field's validator takes its own value type, so
      // reading it through FormField<Object?> fails Dart's covariance check.
      final Object? validator = (field.widget as dynamic).validator;
      final error = validator == null
          ? null
          : (validator as dynamic)(field.value) as String?;
      if (error != field.errorText) field.validate();
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
