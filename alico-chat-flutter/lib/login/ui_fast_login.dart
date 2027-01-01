import 'package:alico_chat/http/http_client.dart';
import 'package:alico_chat/http/http_url.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../pages/ui_dialog_loading.dart';

class UiFastLogin extends StatefulWidget {
  @override
  State<StatefulWidget> createState() {
    return _Widget();
  }
}

class _Widget extends State<UiFastLogin> {
  InputDecoration field(String hint, {Widget? suffix}) => InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: Color(0xffa9a6b8)),
        filled: true,
        fillColor: const Color(0xff23222c),
        suffixIcon: suffix,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0x12ffffff)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0x12ffffff)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0xffff879c)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xff14131a),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        shadowColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        foregroundColor: const Color(0xfff4f2f8),
        title: const Text('登录', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
        children: [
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
            '使用邮箱验证码登录',
            style: TextStyle(color: Color(0xffa9a6b8), fontSize: 14),
          ),
          const SizedBox(height: 28),
          TextField(
            style: const TextStyle(color: Color(0xfff4f2f8)),
            decoration: field('邮箱'),
          ),
          const SizedBox(height: 16),
          TextField(
            style: const TextStyle(color: Color(0xfff4f2f8)),
            decoration: field(
              '验证码',
              suffix: TextButton(
                onPressed: () {
                  _sendCode();
                },
                child: const Text(
                  '发送验证码',
                  style: TextStyle(color: Color(0xffff879c), fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ),
          const SizedBox(height: 28),
          Align(
            alignment: Alignment.centerRight,
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () {
                _login();
              },
              child: Container(
                height: 48,
                width: 112,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  gradient: const LinearGradient(
                    colors: [Color(0xffff8ea3), Color(0xffff6f8e)],
                  ),
                ),
                child: const Text(
                  '登录',
                  style: TextStyle(
                    color: Color(0xff2a1720),
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _login() async {
    UiDialogLoading.show(context, true);
    try {
      await HttpClient.dio.post(HttpUrl.LOGIN, data: {
      }, options: Options(contentType: HttpClient.FORM));
    } catch (e) {
      print(e);
    } finally {
      Navigator.pop(context);
    }
  }

  void _sendCode() {}
}
