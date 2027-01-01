import 'package:image_picker/image_picker.dart';

class HelperImagePicker {
  static Future<XFile?> selectImage({ImageSource source = ImageSource.gallery}) async {
    final ImagePicker picker = ImagePicker();
    final XFile? image = await picker.pickImage(source: source);
    return image;
  }
}
