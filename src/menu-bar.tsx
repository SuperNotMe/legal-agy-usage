import { MenuBarExtra } from "@raycast/api";
import { loadQuotaView } from "./quota";

// Tinycast 会把没有 onAction 的菜单行显示成灰色，所以每行都挂一个空动作。
const keepEnabled = () => {};

export default function Command() {
  const { title, groups } = loadQuotaView();

  return (
    <MenuBarExtra title={title}>
      {groups.length === 0 ? (
        <MenuBarExtra.Item title="运行一次 agy 后显示额度" onAction={keepEnabled} />
      ) : (
        groups.map((group) => (
          <MenuBarExtra.Section key={group.prefix} title={group.title}>
            {group.rows.map((row) => (
              <MenuBarExtra.Item key={row.id} title={row.title} subtitle={row.subtitle} onAction={keepEnabled} />
            ))}
          </MenuBarExtra.Section>
        ))
      )}
    </MenuBarExtra>
  );
}
