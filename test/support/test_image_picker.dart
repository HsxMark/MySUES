import 'package:image_picker_android/image_picker_android.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';

class TestImagePicker extends ImagePickerAndroid {
  ImageSource? source;
  Future<XFile?> Function() select = () async => null;
  LostDataResponse lost = LostDataResponse.empty();

  @override
  Future<XFile?> getImageFromSource({
    required ImageSource source,
    ImagePickerOptions options = const ImagePickerOptions(),
  }) {
    this.source = source;
    return select();
  }

  @override
  Future<LostDataResponse> getLostData() async => lost;
}
