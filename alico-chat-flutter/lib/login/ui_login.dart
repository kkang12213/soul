import 'dart:io';

import 'package:alico_chat/helper/helper_info.dart';
import 'package:alico_chat/helper/helper_navigator.dart';
import 'package:alico_chat/helper/snack_bar.dart';
import 'package:alico_chat/http/http_client.dart';
import 'package:alico_chat/http/http_url.dart';
import 'package:alico_chat/pages/ui_exist_user_list.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../entity/entity_user.dart';
import '../pages/ui_dialog_loading.dart';
import '../ui_main.dart';
import '../pages/ui_select_gender.dart';

class UiLogin extends StatefulWidget {
  @override
  State<StatefulWidget> createState() {
    return _Widget();
  }
}

class _Widget extends State<UiLogin> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xff14131a),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        shadowColor: Colors.transparent,
        elevation: 0,
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Column(
            children: [
              const Spacer(flex: 2),
              Container(
                width: 96,
                height: 96,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(28),
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xffff8ea3), Color(0xffbea1ff)],
                  ),
                ),
                child: const Center(
                  child: Text('🪐', style: TextStyle(fontSize: 44)),
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'AlicoChat',
                style: TextStyle(
                  color: Color(0xfff4f2f8),
                  fontSize: 32,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                '上游开发登录入口',
                style: TextStyle(color: Color(0xffa9a6b8), fontSize: 14),
              ),
              const Spacer(flex: 3),
              InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () {
                  HelperNavigator.push(context, UiExistUserList());
                },
                child: Container(
                  height: 52,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: const Color(0xff23222c),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Text(
                    '选择已有用户',
                    style: TextStyle(
                      color: Color(0xfff4f2f8),
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () {
                  _login();
                },
                child: Container(
                  height: 52,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    gradient: const LinearGradient(
                      colors: [Color(0xffff8ea3), Color(0xffff6f8e)],
                    ),
                  ),
                  child: const Text(
                    '快捷登录',
                    style: TextStyle(
                      color: Color(0xff2a1720),
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              Visibility(
                visible: false,
                child: InkWell(
                  child: Container(
                    margin: const EdgeInsets.only(right: 50, left: 50),
                    height: 50,
                    alignment: AlignmentDirectional.center,
                    decoration: BoxDecoration(
                      color: const Color(0xffff879c),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Text(
                      '登录',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                  onTap: () {
                    _login();
                  },
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                '本地体验版使用 lib/local.dart 入口，此页为上游保留页面',
                textAlign: TextAlign.center,
                style: TextStyle(color: Color(0xffa9a6b8), fontSize: 12),
              ),
              const SizedBox(height: 28),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _login() async {
    UiDialogLoading.show(context, true);
    try {
      String deviceId = await HelperInfo.getDeviceUnique();
      var data =
          await HttpClient.dio.post(HttpUrl.LOGIN, data: {"deviceId": deviceId}, options: Options(contentType: HttpClient.FORM)).checkResponse();
      Navigator.pop(context);
      await EntityUser.saveAccount(data);
      var sex = data["sex"];
      if (sex == 1 || sex == 2) {
        HelperNavigator.push(context, UiMain());
      } else {
        HelperNavigator.push(context, UiSelectGender());
      }
    } catch (e) {
      SnackBarUtil.showSnackBar(context, "登录失败：$e");
      Navigator.pop(context);
    }
  }

  void _sendCode() {}
}
