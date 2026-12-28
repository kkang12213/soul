package net.lab1024.sa.admin.module.business.user;

import net.lab1024.sa.admin.util.AdminRequestUtil;
import net.lab1024.sa.base.common.domain.ResponseDTO;
import org.springframework.beans.factory.annotation.Qualifier;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.web.bind.annotation.*;

import javax.sql.DataSource;
import java.awt.image.BufferedImage;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import javax.imageio.ImageIO;
import javax.imageio.ImageReader;
import javax.imageio.stream.ImageInputStream;
import org.springframework.web.multipart.MultipartFile;
import org.springframework.jdbc.datasource.DataSourceTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;
import java.util.*;

@RestController
@ConditionalOnProperty(name = "local.shop.enabled", havingValue = "true")
@RequestMapping("/localShop")
public class LocalShopController {
    private final JdbcTemplate db;

    public LocalShopController(@Qualifier("masterDataSource") DataSource source) {
        db = new JdbcTemplate(source);
    }

    private boolean admin() {
        return Boolean.TRUE.equals(AdminRequestUtil.getRequestUser().getAdministratorFlag());
    }

    @GetMapping("/summary")
    public ResponseDTO<Map<String, Object>> summary() {
        if (!admin()) return ResponseDTO.userErrorParam("仅限管理员");
        Map<String, Object> result = new HashMap<>();
        result.put("catalog", db.queryForList("SELECT g.*, COALESCE(SUM(b.quantity),0) AS stock FROM local_gift g LEFT JOIN local_bag b ON b.slot=g.slot GROUP BY g.slot ORDER BY g.slot"));
        result.put("members", db.queryForList("SELECT user_id AS uid,nickname,avatar,vip_expire_time AS expiry, IF(vip=1 AND vip_expire_time>UNIX_TIMESTAMP(),1,0) AS active FROM oc_user ORDER BY user_id"));
        result.put("media", db.queryForList("SELECT media_id AS media,owner_id AS uid,target,created_at AS posted FROM local_media WHERE target IN ('avatar','post') AND photo IS NOT NULL ORDER BY created_at DESC LIMIT 60"));
        result.put("orders", db.queryForList("SELECT sender,recipient,body,gift_cost AS price,created_at AS sent FROM local_message WHERE gift_cost>0 ORDER BY id DESC LIMIT 100"));
        result.put("sms",db.queryForList("SELECT id,masked,state,created FROM local_sms_log ORDER BY id DESC LIMIT 100"));
        result.put("features",db.queryForList("SELECT feature,title,enabled FROM local_feature ORDER BY feature"));
        result.put("posts",db.queryForList("SELECT activity_id AS id,user_id AS uid,content,CAST(is_hidden AS UNSIGNED) AS hidden FROM oc_activity ORDER BY activity_id DESC LIMIT 200"));
        result.put("cases", db.queryForList("SELECT id,owner,peer,kind,note,state,reply,created FROM local_case ORDER BY state='pending' DESC,id DESC LIMIT 500"));
        result.put("invites", db.queryForList("SELECT uid,inviter,bound FROM local_invite WHERE inviter IS NOT NULL ORDER BY bound DESC"));
        result.put("notices", db.queryForList("SELECT id,body,active,created FROM local_notice ORDER BY id DESC LIMIT 100"));
        result.put("overview", db.queryForMap("SELECT (SELECT COUNT(*) FROM oc_user) AS users,(SELECT COUNT(*) FROM local_case WHERE state='pending') AS pending,(SELECT COUNT(*) FROM local_invite WHERE inviter IS NOT NULL) AS invited,(SELECT COUNT(*) FROM local_call WHERE state='connected') AS calls"));
        result.put("recharges", db.queryForList("SELECT l.id,l.user_id AS uid,l.amount,r.channel,r.yuan,DATE_FORMAT(l.created_at,'%Y-%m-%d %H:%i') AS stamp FROM local_recharge r JOIN local_ledger l ON l.id=r.ledger_id ORDER BY l.id DESC LIMIT 100"));
        result.put("profiles", db.queryForList("SELECT u.user_id AS uid,u.nickname,i.live_city AS city,i.height,i.weight,i.profession,TIMESTAMPDIFF(YEAR,NULLIF(i.birthday,''),CURDATE()) AS age FROM oc_user u JOIN oc_user_info i ON u.user_id=i.user_id ORDER BY u.user_id DESC"));
        result.put("calls", db.queryForList("SELECT caller,callee,mode,state,started_at AS started,TIMESTAMPDIFF(SECOND,connected_at,COALESCE(ended_at,NOW())) AS seconds FROM local_call ORDER BY started_at DESC LIMIT 100"));
        result.put("deliveries", db.queryForList("SELECT recipient,kind,state,attempts,created_at AS created FROM local_delivery ORDER BY id DESC LIMIT 100"));
        return ResponseDTO.ok(result);
    }

    @GetMapping("/photo/{id}")
    public ResponseDTO<String> photo(@PathVariable String id) {
        if (!admin()) return ResponseDTO.userErrorParam("仅限管理员");
        List<byte[]> rows = db.queryForList("SELECT photo FROM local_media WHERE media_id=? AND target IN ('avatar','post') AND photo IS NOT NULL",byte[].class,id);
        if (rows.isEmpty()) return ResponseDTO.userErrorParam("图片不可用");
        return ResponseDTO.ok("data:image/jpeg;base64," + Base64.getEncoder().encodeToString(rows.get(0)));
    }

    @PostMapping("/avatar")
    public ResponseDTO<String> avatar(@RequestParam int uid, @RequestParam MultipartFile file) {
        if (!admin()) return ResponseDTO.userErrorParam("仅限管理员");
        if (file.isEmpty() || file.getSize() > 5242880) return ResponseDTO.userErrorParam("头像不能超过 5 MB");
        try (java.io.InputStream source = file.getInputStream();
             ImageInputStream input = ImageIO.createImageInputStream(source)) {
            Iterator<ImageReader> readers = ImageIO.getImageReaders(input);
            if (!readers.hasNext()) return ResponseDTO.userErrorParam("无效图片");
            ImageReader reader = readers.next();
            ByteArrayOutputStream output = new ByteArrayOutputStream();
            try {
                reader.setInput(input);
                if (!Arrays.asList("png","jpeg").contains(reader.getFormatName().toLowerCase(Locale.ROOT)))
                    return ResponseDTO.userErrorParam("请选择 JPEG 或 PNG");
                int width=reader.getWidth(0), height=reader.getHeight(0);
                if (width>8192 || height>8192 || (long)width*height>20000000)
                    return ResponseDTO.userErrorParam("图片尺寸过大");
                BufferedImage rgb = new BufferedImage(512,512,BufferedImage.TYPE_INT_RGB);
                java.awt.Graphics g = rgb.getGraphics();
                int size = Math.min(width,height);
                try {
                    g.drawImage(reader.read(0).getSubimage((width-size)/2,(height-size)/2,size,size),0,0,512,512,java.awt.Color.WHITE,null);
                } finally { g.dispose(); }
                ImageIO.write(rgb,"jpeg",output);
            } finally { reader.dispose(); }
            String key = UUID.randomUUID().toString();
            TransactionTemplate tx = new TransactionTemplate(new DataSourceTransactionManager(db.getDataSource()));
            return tx.execute(status -> {
                if (db.update("UPDATE oc_user SET avatar=? WHERE user_id=?",key,uid)!=1)
                    return ResponseDTO.userErrorParam("用户不存在");
                db.update("INSERT INTO local_media(media_id,owner_id,target,photo) VALUES (?,?,'avatar',?)",key,uid,output.toByteArray());
                return ResponseDTO.ok(key);
            });
        } catch (IOException e) {
            return ResponseDTO.userErrorParam("无法读取图片");
        }
    }

    public static class Change {
        public Integer slot, price, enabled, premium, uid;
        public Long expiry, caseId, noticeId;
        public String decision, reply, notice, feature;
        public Integer postId;
        public String media;
    }

    @PostMapping("/change")
    public ResponseDTO<String> change(@RequestBody Change form) {
        if (!admin()) return ResponseDTO.userErrorParam("仅限管理员");
        int count;
        if(form.feature!=null || form.postId!=null) {
            if(!Arrays.asList(0,1).contains(form.enabled)) return ResponseDTO.userErrorParam("状态无效");
            if(form.feature!=null) count=db.update("UPDATE local_feature SET enabled=? WHERE feature=?",form.enabled,form.feature);
            else count=db.update("UPDATE oc_activity SET is_hidden=? WHERE activity_id=?",1-form.enabled,form.postId);
        } else if (form.caseId != null) {
            if (!Arrays.asList("approved","rejected").contains(form.decision) || form.reply==null || form.reply.trim().isEmpty() || form.reply.length()>200)
                return ResponseDTO.userErrorParam("请选择处理结果并填写回复");
            count=db.update("UPDATE local_case SET state=?,reply=?,reviewed=NOW() WHERE id=? AND state='pending'",form.decision,form.reply.trim(),form.caseId);
            if (count==0) return ResponseDTO.userErrorParam("工单已处理或不存在，请刷新");
        } else if (form.noticeId != null) {
            count=db.update("UPDATE local_notice SET active=0 WHERE id=? AND active=1",form.noticeId);
        } else if (form.notice != null) {
            if (form.notice.trim().isEmpty() || form.notice.length()>300) return ResponseDTO.userErrorParam("请输入1至300字公告");
            count=db.update("INSERT INTO local_notice(body) VALUES (?)",form.notice.trim());
        } else if (form.media != null) {
            count = db.update("UPDATE local_media m LEFT JOIN oc_user u ON u.user_id=m.owner_id AND u.avatar=? AND m.target='avatar' SET m.photo=NULL,u.avatar='' WHERE m.media_id=? AND m.target IN ('avatar','post') AND m.photo IS NOT NULL",form.media,form.media);
        } else if (form.uid != null && form.expiry != null) {
            if (form.expiry != 0 && (form.expiry <= System.currentTimeMillis()/1000 || form.expiry > 4102444800L))
                return ResponseDTO.userErrorParam("请选择未来的有效时间");
            count = db.update("UPDATE oc_user SET vip=?,vip_expire_time=? WHERE user_id=?",form.expiry>0?1:0,form.expiry,form.uid);
        } else {
            if (form.slot == null || form.price == null || form.price < 1 || form.price > 100000 ||
                !Arrays.asList(0,1).contains(form.enabled) || !Arrays.asList(0,1).contains(form.premium))
                return ResponseDTO.userErrorParam("商品配置错误");
            count = db.update("UPDATE local_gift SET price=?,enabled=?,premium=? WHERE slot=?",form.price,form.enabled,form.premium,form.slot);
        }
        return count>0 ? ResponseDTO.ok("已保存") : ResponseDTO.userErrorParam("记录不存在");
    }
}
